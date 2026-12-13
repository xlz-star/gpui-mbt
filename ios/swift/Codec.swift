import Foundation

// 动态 MethodChannel / EventChannel 使用的二进制值编码，与 channel/codec.mbt 的
// Value 逐字节互操作。格式定义见 codec.mbt 文件头，这里只列要点：
//
//   一条消息恰好是一个值，没有头部；多字节整数均为小端。
//   0x00 null / 0x01 false / 0x02 true（无负载）
//   0x03 int（8 字节补码）/ 0x04 double（8 字节 IEEE-754 位模式）
//   0x05 string（len + UTF-8）/ 0x06 bytes（len + 原始字节）
//   0x07 list（count + 各元素）/ 0x08 map（count + 各组 key、value）
//   len / count 是最短编码的无符号 LEB128，至多 5 字节，值 ≤ 0x7FFFFFFF。
//
// 解码是严格的，任何畸形输入都以 GPUICodecError 报错，不会越界读取，也不会按
// 恶意声明的长度预先分配内存。map 的键顺序不属于格式：Swift 字典无序，编码出的
// 键顺序每次运行都可能不同，对端不能依赖它。

/// 通道上传输的动态值。
enum GPUIValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case bytes(Data)
    case list([GPUIValue])
    case map([String: GPUIValue])

    /// 容器（list / map）的最大嵌套层数。编码和解码都遵守，必须与 MoonBit 一侧的
    /// MAX_DEPTH 相同。
    static let maxNestingDepth = 128

    /// 编码成一条消息。嵌套超过 `maxNestingDepth` 层，或 string / bytes / 容器
    /// 长度超过 0x7FFFFFFF 时抛出错误。
    func encoded() throws -> Data {
        var writer = GPUIWriter()
        try writer.write(self, depth: 0)
        return writer.bytes
    }

    /// 从一条完整的消息解出值；消息必须恰好是一个值，不允许多余字节。
    static func decode(_ data: Data) throws -> GPUIValue {
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) throws -> GPUIValue in
            var reader = GPUIReader(buffer: raw)
            let value = try reader.readValue(depth: 0)
            guard reader.position == raw.count else {
                throw GPUICodecError.trailingBytes(offset: reader.position)
            }
            return value
        }
    }
}

/// 编解码错误。`offset` 是出错位置（相对消息起点的字节偏移），含义与 MoonBit 的
/// CodecError 一一对应，`description` 也与 MoonBit 侧的 Debug 输出一致。
enum GPUICodecError: Error, Equatable, Sendable, CustomStringConvertible {
    /// 在 offset 处还需要更多字节。
    case truncated(offset: Int)
    /// offset 处的 tag 不认识。
    case unknownTag(offset: Int, tag: UInt8)
    /// offset 处的 len / count 不是合法的最短 LEB128，或超过 0x7FFFFFFF。
    case badLength(offset: Int)
    /// 从 offset 开始的字符串负载不是合法 UTF-8。
    case badUTF8(offset: Int)
    /// 同一个 map 中出现重复的 key。Swift 比较字符串按 Unicode 规范等价，所以字节
    /// 不同但规范等价的两个 key（如 "é" 与 "e\u{301}"）也会被当作重复。
    case duplicateKey(String)
    /// 容器嵌套超过 `GPUIValue.maxNestingDepth`。
    case tooDeep
    /// 一个完整的值之后还有多余字节。
    case trailingBytes(offset: Int)
    /// 编码时某个长度超出 0x7FFFFFFF。
    case tooLarge

    var description: String {
        switch self {
        case .truncated(let offset): return "Truncated(\(offset))"
        case .unknownTag(let offset, let tag): return "UnknownTag(\(offset),\(tag))"
        case .badLength(let offset): return "BadLength(\(offset))"
        case .badUTF8(let offset): return "BadUtf8(\(offset))"
        case .duplicateKey(let key): return "DuplicateKey(\(key))"
        case .tooDeep: return "TooDeep"
        case .trailingBytes(let offset): return "TrailingBytes(\(offset))"
        case .tooLarge: return "TooLarge"
        }
    }
}

// MARK: - 编码

private struct GPUIWriter {
    var bytes = Data()

    /// 写 len / count（n 必须 >= 0）。
    mutating func writeLength(_ n: Int) throws {
        guard n <= Int(Int32.max) else { throw GPUICodecError.tooLarge }
        var rest = UInt32(n)
        while rest >= 0x80 {
            bytes.append(UInt8(truncatingIfNeeded: rest) | 0x80)
            rest >>= 7
        }
        bytes.append(UInt8(rest))
    }

    mutating func writeLittleEndian(_ value: UInt64) {
        withUnsafeBytes(of: value.littleEndian) { bytes.append(contentsOf: $0) }
    }

    mutating func writeString(_ string: String) throws {
        // withUTF8 会让非原生（例如桥接自 NSString）的字符串先变成连续的 UTF-8。
        var contiguous = string
        try contiguous.withUTF8 { utf8 in
            try writeLength(utf8.count)
            bytes.append(contentsOf: utf8)
        }
    }

    mutating func write(_ value: GPUIValue, depth: Int) throws {
        switch value {
        case .null:
            bytes.append(0x00)
        case .bool(let flag):
            bytes.append(flag ? 0x02 : 0x01)
        case .int(let number):
            bytes.append(0x03)
            writeLittleEndian(UInt64(bitPattern: number))
        case .double(let number):
            bytes.append(0x04)
            writeLittleEndian(number.bitPattern)
        case .string(let string):
            bytes.append(0x05)
            try writeString(string)
        case .bytes(let data):
            bytes.append(0x06)
            try writeLength(data.count)
            bytes.append(data)
        case .list(let items):
            guard depth < GPUIValue.maxNestingDepth else { throw GPUICodecError.tooDeep }
            bytes.append(0x07)
            try writeLength(items.count)
            for item in items {
                try write(item, depth: depth + 1)
            }
        case .map(let entries):
            guard depth < GPUIValue.maxNestingDepth else { throw GPUICodecError.tooDeep }
            bytes.append(0x08)
            try writeLength(entries.count)
            for (key, item) in entries {
                try writeString(key)
                try write(item, depth: depth + 1)
            }
        }
    }
}

// MARK: - 解码

private struct GPUIReader {
    let buffer: UnsafeRawBufferPointer
    var position = 0

    init(buffer: UnsafeRawBufferPointer) {
        self.buffer = buffer
    }

    /// 确认还剩至少 n 个字节（n 不会为负）。写成减法是为了不让 position + n 溢出。
    func need(_ n: Int) throws {
        guard n <= buffer.count - position else {
            throw GPUICodecError.truncated(offset: position)
        }
    }

    mutating func readByte() throws -> UInt8 {
        try need(1)
        let byte = buffer[position]
        position += 1
        return byte
    }

    mutating func readUInt64() throws -> UInt64 {
        try need(8)
        let bits = buffer.loadUnaligned(fromByteOffset: position, as: UInt64.self)
        position += 8
        return UInt64(littleEndian: bits)
    }

    /// 读 len / count：最短编码的无符号 LEB128，至多 5 字节，结果 <= 0x7FFFFFFF。
    mutating func readLength() throws -> Int {
        let start = position
        var result = 0
        for i in 0..<5 {
            let byte = Int(try readByte())
            if i == 4 && byte > 0x07 {
                // 第 5 个字节只能带 bit 28..30，且不能再有后续字节。
                throw GPUICodecError.badLength(offset: start)
            }
            result |= (byte & 0x7F) << (i * 7)
            if byte < 0x80 {
                // 多字节编码的最后一个字节为 0 说明本可以更短。
                if i > 0 && byte == 0 { throw GPUICodecError.badLength(offset: start) }
                return result
            }
        }
        // i == 4 时上面必然返回或抛错。
        throw GPUICodecError.badLength(offset: start)
    }

    /// 取出接下来 n 个字节的视图并前进（n 已由调用方经 need 核对）。
    mutating func take(_ n: Int) -> UnsafeRawBufferPointer {
        let slice = UnsafeRawBufferPointer(rebasing: buffer[position..<position + n])
        position += n
        return slice
    }

    mutating func readString() throws -> String {
        let length = try readLength()
        try need(length)
        let start = position
        let utf8 = take(length)
        // String(decoding:) 会把非法序列修复成 U+FFFD。合法输入一定逐字节还原，
        // 所以修复后的字节与输入不同就说明输入不是合法 UTF-8。
        var string = String(decoding: utf8, as: UTF8.self)
        let intact = string.withUTF8 { repaired in
            repaired.count == length && (length == 0 || memcmp(repaired.baseAddress!, utf8.baseAddress!, length) == 0)
        }
        guard intact else { throw GPUICodecError.badUTF8(offset: start) }
        return string
    }

    mutating func readValue(depth: Int) throws -> GPUIValue {
        let tag = try readByte()
        switch tag {
        case 0x00:
            return .null
        case 0x01:
            return .bool(false)
        case 0x02:
            return .bool(true)
        case 0x03:
            return .int(Int64(bitPattern: try readUInt64()))
        case 0x04:
            return .double(Double(bitPattern: try readUInt64()))
        case 0x05:
            return .string(try readString())
        case 0x06:
            let length = try readLength()
            try need(length)
            return .bytes(Data(take(length)))
        case 0x07:
            guard depth < GPUIValue.maxNestingDepth else { throw GPUICodecError.tooDeep }
            let count = try readLength()
            // 每个元素至少占 1 字节，先核对再按 count 预留容量。
            try need(count)
            var items: [GPUIValue] = []
            items.reserveCapacity(count)
            for _ in 0..<count {
                items.append(try readValue(depth: depth + 1))
            }
            return .list(items)
        case 0x08:
            guard depth < GPUIValue.maxNestingDepth else { throw GPUICodecError.tooDeep }
            let count = try readLength()
            // 每组 key + value 至少占 2 字节（len 1 字节 + value tag 1 字节）。
            guard count <= (buffer.count - position) / 2 else {
                throw GPUICodecError.truncated(offset: position)
            }
            var entries = [String: GPUIValue](minimumCapacity: count)
            for _ in 0..<count {
                let key = try readString()
                let item = try readValue(depth: depth + 1)
                if entries.updateValue(item, forKey: key) != nil {
                    throw GPUICodecError.duplicateKey(key)
                }
            }
            return .map(entries)
        default:
            throw GPUICodecError.unknownTag(offset: position - 1, tag: tag)
        }
    }
}
