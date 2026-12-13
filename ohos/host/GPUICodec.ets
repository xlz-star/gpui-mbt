// 与 channel/codec.mbt 共用的格式。bigint 表示 Int64，所有 number（含整数值）均表示 Double。
export type ChannelValue = null | boolean | bigint | number | string | Uint8Array |
  Array<ChannelValue> | Map<string, ChannelValue>

export class CodecError extends Error {
  constructor(message: string) {
    super(message)
  }
}

enum Tag {
  Null = 0,
  False = 1,
  True = 2,
  Int = 3,
  Double = 4,
  String = 5,
  Bytes = 6,
  List = 7,
  Map = 8
}

const MAX_DEPTH = 128
const MAX_LENGTH = 0x7fffffff

class Writer {
  private data: Uint8Array = new Uint8Array(64)
  private view: DataView = new DataView(this.data.buffer)
  private pos: number = 0

  private reserve(count: number): void {
    const needed = this.pos + count
    if (needed <= this.data.length) return
    if (needed > MAX_LENGTH) throw new CodecError('消息过大')
    const next = new Uint8Array(Math.max(needed, Math.min(MAX_LENGTH, this.data.length * 2)))
    next.set(this.data.subarray(0, this.pos))
    this.data = next
    this.view = new DataView(next.buffer)
  }

  private byte(value: number): void {
    this.reserve(1)
    this.data[this.pos++] = value
  }

  private length(value: number): void {
    if (value > MAX_LENGTH) throw new CodecError('长度超出范围')
    while (value >= 128) {
      this.byte((value & 127) | 128)
      value >>>= 7
    }
    this.byte(value)
  }

  // 先校验代理对并统计 UTF-8 字节数，再直接写入输出缓冲区。开头的 BOM 和 NUL 均是正文。
  private string(text: string): void {
    if (text.length > 0x2aaaaaaa) throw new CodecError('字符串过长')
    let size = 0
    for (let i = 0; i < text.length; i++) {
      const c = text.codePointAt(i)!
      if (c >= 0xd800 && c <= 0xdfff) throw new CodecError('孤立的 UTF-16 代理')
      if (c > 0xffff) i++
      size += c < 0x80 ? 1 : c < 0x800 ? 2 : c < 0x10000 ? 3 : 4
    }
    this.length(size)
    this.reserve(size)
    for (let i = 0; i < text.length; i++) {
      const c = text.codePointAt(i)!
      if (c < 0x80) {
        this.data[this.pos++] = c
        continue
      }
      if (c < 0x800) {
        this.data[this.pos++] = 0xc0 | (c >> 6)
      } else {
        if (c < 0x10000) {
          this.data[this.pos++] = 0xe0 | (c >> 12)
        } else {
          i++
          this.data[this.pos++] = 0xf0 | (c >> 18)
          this.data[this.pos++] = 0x80 | ((c >> 12) & 63)
        }
        this.data[this.pos++] = 0x80 | ((c >> 6) & 63)
      }
      this.data[this.pos++] = 0x80 | (c & 63)
    }
  }

  value(value: ChannelValue, depth: number): void {
    if (value === null) {
      this.byte(Tag.Null)
    } else if (typeof value === 'boolean') {
      this.byte(value ? Tag.True : Tag.False)
    } else if (typeof value === 'bigint') {
      if (BigInt.asIntN(64, value) !== value) throw new CodecError('整数超出 Int64 范围')
      this.reserve(9)
      this.data[this.pos++] = Tag.Int
      this.view.setBigInt64(this.pos, value, true)
      this.pos += 8
    } else if (typeof value === 'number') {
      this.reserve(9)
      this.data[this.pos++] = Tag.Double
      this.view.setFloat64(this.pos, value, true)
      this.pos += 8
    } else if (typeof value === 'string') {
      this.byte(Tag.String)
      this.string(value)
    } else if (value instanceof Uint8Array) {
      this.byte(Tag.Bytes)
      this.length(value.length)
      this.reserve(value.length)
      this.data.set(value, this.pos)
      this.pos += value.length
    } else if (depth >= MAX_DEPTH) {
      throw new CodecError('嵌套过深')
    } else if (value instanceof Array) {
      this.byte(Tag.List)
      this.length(value.length)
      for (const item of value) this.value(item, depth + 1)
    } else if (value instanceof Map) {
      this.byte(Tag.Map)
      this.length(value.size)
      value.forEach((item: ChannelValue, key: string) => {
        if (typeof key !== 'string') throw new CodecError('键必须为字符串')
        this.string(key)
        this.value(item, depth + 1)
      })
    } else {
      throw new CodecError('不支持的通道值类型')
    }
  }

  bytes(): Uint8Array {
    return this.data.subarray(0, this.pos)
  }
}

class Reader {
  private readonly data: Uint8Array
  private readonly view: DataView
  private pos: number = 0

  constructor(data: Uint8Array) {
    this.data = data
    this.view = new DataView(data.buffer, data.byteOffset, data.byteLength)
  }

  private byte(): number {
    if (this.pos >= this.data.length) throw new CodecError('消息被截断')
    return this.data[this.pos++]
  }

  // 最短无符号 LEB128。先检查剩余字节数，再按声明长度分配，每对键值至少占两字节。
  private length(unit: number): number {
    let result = 0
    for (let shift = 0; shift <= 28; shift += 7) {
      const b = this.byte()
      if (shift === 28 && b > 7) break
      result |= (b & 127) << shift
      if (b < 128) {
        if (shift > 0 && b === 0) break
        if (result * unit > this.data.length - this.pos) throw new CodecError('消息被截断')
        return result
      }
    }
    throw new CodecError('非法长度')
  }

  private string(): string {
    const size = this.length(1)
    const end = this.pos + size
    let text = ''
    while (this.pos < end) {
      const b = this.data[this.pos++]
      if (b < 0x80) {
        text += String.fromCharCode(b)
        continue
      }
      if (b < 0xc2 || b > 0xf4) throw new CodecError('非法 UTF-8 首字节')
      const extra = b < 0xe0 ? 1 : b < 0xf0 ? 2 : 3
      if (end - this.pos < extra) throw new CodecError('UTF-8 被截断')
      let c = b & (0x3f >> extra)
      for (let i = 0; i < extra; i++) {
        const next = this.data[this.pos++]
        if ((next & 0xc0) !== 0x80) throw new CodecError('非法 UTF-8 后续字节')
        c = (c << 6) | (next & 63)
      }
      if ((extra === 2 && c < 0x800) || (extra === 3 && c < 0x10000) ||
        (c >= 0xd800 && c <= 0xdfff) || c > 0x10ffff) {
        throw new CodecError('非法 UTF-8 码点或过长编码')
      }
      text += String.fromCodePoint(c)
    }
    return text
  }

  private value(depth: number): ChannelValue {
    const tag = this.byte()
    if ((tag === Tag.List || tag === Tag.Map) && depth >= MAX_DEPTH) throw new CodecError('嵌套过深')
    switch (tag) {
      case Tag.Null: return null
      case Tag.False: return false
      case Tag.True: return true
      case Tag.Int:
      case Tag.Double: {
        if (this.data.length - this.pos < 8) throw new CodecError('消息被截断')
        const start = this.pos
        this.pos += 8
        return tag === Tag.Int ? this.view.getBigInt64(start, true) : this.view.getFloat64(start, true)
      }
      case Tag.String: return this.string()
      case Tag.Bytes: {
        const size = this.length(1)
        const start = this.pos
        this.pos += size
        return this.data.slice(start, this.pos)
      }
      case Tag.List: {
        const count = this.length(1)
        const items = new Array<ChannelValue>(count)
        for (let i = 0; i < count; i++) items[i] = this.value(depth + 1)
        return items
      }
      case Tag.Map: {
        const count = this.length(2)
        const items = new Map<string, ChannelValue>()
        for (let i = 0; i < count; i++) {
          const key = this.string()
          items.set(key, this.value(depth + 1))
          if (items.size !== i + 1) throw new CodecError('重复的键')
        }
        return items
      }
      default: throw new CodecError(`未知的值标签 ${tag}`)
    }
  }

  read(): ChannelValue {
    const value = this.value(0)
    if (this.pos !== this.data.length) throw new CodecError('消息末尾存在多余字节')
    return value
  }
}

export class GPUICodec {
  static encode(value: ChannelValue): Uint8Array {
    const writer = new Writer()
    writer.value(value, 0)
    return writer.bytes()
  }

  static decode(data: Uint8Array): ChannelValue {
    return new Reader(data).read()
  }
}
