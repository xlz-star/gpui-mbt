import Foundation

// 原生只读缓冲区 `GPUIBuffer`（ios/buffer/GPUIBuffer.h）的 Swift 句柄。内容创建后
// 不变，引用计数是原子的，所以可以零拷贝地在 Swift、MoonBit 和工作线程之间传递。
//
//   Swift → MoonBit：把 `buffer.raw` 交给应用的 C 桩，C 里 `gpui_buffer_wrap_retain(raw)`
//                    包成 `@buffer.Buffer`，Swift 继续持有自己的引用；
//   MoonBit → Swift：C 里 `gpui_buffer_unwrap_retain(object)` 取出一份引用，
//                    Swift 用 `GPUINativeBuffer(adopting:)` 接管。
//
// 复制只发生在 `init(copying:)` 和 `copyBytes(in:)`；`nsData` 是零拷贝视图。

/// 持有一份原生缓冲区引用的 Swift 对象；对象释放时放掉这份引用。
final class GPUINativeBuffer: @unchecked Sendable {
    /// 底层缓冲区，只在本对象存活期间有效。
    let raw: OpaquePointer

    /// 接管已有的一份引用（`gpui_buffer_create_*`、`gpui_buffer_unwrap_retain` 的返回值）。
    init(adopting raw: OpaquePointer) {
        self.raw = raw
    }

    /// 另外 retain 一份，调用者原来的引用不受影响。
    convenience init(retaining raw: OpaquePointer) {
        self.init(adopting: gpui_buffer_retain(raw)!)
    }

    deinit {
        gpui_buffer_release(raw)
    }

    // MARK: 创建

    /// 复制 `bytes` 进缓冲区自己的内存。
    convenience init(copying bytes: UnsafeRawBufferPointer) {
        guard let raw = gpui_buffer_create_copy(bytes.baseAddress, bytes.count) else {
            preconditionFailure("GPUIBuffer: 内存不足")
        }
        self.init(adopting: raw)
    }

    /// 复制 `Data`。`Data` 没有稳定的内存地址保证，所以总是复制；要零拷贝用 `NSData`。
    convenience init(copying data: Data) {
        let raw: OpaquePointer? = data.withUnsafeBytes {
            gpui_buffer_create_copy($0.baseAddress, $0.count)
        }
        guard let raw else { preconditionFailure("GPUIBuffer: 内存不足") }
        self.init(adopting: raw)
    }

    /// 零拷贝引用 `bytes`：它必须在 `onRelease` 运行前保持有效且不被修改。最后一份引用
    /// 释放时 `onRelease` 运行一次，可能在任意线程。
    convenience init(noCopy bytes: UnsafeRawBufferPointer, onRelease: @escaping @Sendable () -> Void) {
        let context = Unmanaged.passRetained(ReleaseBox(onRelease)).toOpaque()
        // 创建失败时 C 会先调用释放回调再返回 NULL，不会泄漏。
        guard let raw = gpui_buffer_create_external(bytes.baseAddress, bytes.count, { context, _, _ in
            Unmanaged<ReleaseBox>.fromOpaque(context!).takeRetainedValue().run()
        }, context) else {
            preconditionFailure("GPUIBuffer: 内存不足")
        }
        self.init(adopting: raw)
    }

    /// 零拷贝引用 `NSData` 的内容（`NSMutableData` 先复制成不可变的）。
    convenience init(noCopy data: NSData) {
        let owner = data.copy() as! NSData
        // 直接由 C 持有不可变副本，释放时只交回引用，无须跨线程捕获 NSData。
        let context = Unmanaged.passRetained(owner).toOpaque()
        guard let raw = gpui_buffer_create_external(owner.bytes, owner.length, { context, _, _ in
            Unmanaged<NSData>.fromOpaque(context!).release()
        }, context) else {
            preconditionFailure("GPUIBuffer: 内存不足")
        }
        self.init(adopting: raw)
    }

    // MARK: 读取

    var count: Int { gpui_buffer_length(raw) }

    /// 在闭包里读取全部内容；指针只在闭包内有效。
    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try withExtendedLifetime(self) {
            try body(UnsafeRawBufferPointer(start: gpui_buffer_bytes(raw), count: gpui_buffer_length(raw)))
        }
    }

    /// 零拷贝的只读 `NSData` 视图，持有本缓冲区的一份引用，`NSData` 释放后才放掉。
    /// 不要转成 `Data` 再修改：`Data` 唯一引用时会原地写，写进只读内存。
    var nsData: NSData {
        NSData(bytesNoCopy: UnsafeMutableRawPointer(mutating: gpui_buffer_bytes(raw)),
               length: gpui_buffer_length(raw),
               deallocator: { [self] _, _ in withExtendedLifetime(self) {} })
    }

    /// 显式局部复制；`range` 越界返回 nil。
    func copyBytes(in range: Range<Int>) -> Data? {
        guard range.lowerBound >= 0, range.upperBound <= count else { return nil }
        return withExtendedLifetime(self) {
            Data(bytes: gpui_buffer_bytes(raw) + range.lowerBound, count: range.count)
        }
    }

    /// 零拷贝子视图，持有原缓冲区的引用；`range` 越界返回 nil。
    func slice(_ range: Range<Int>) -> GPUINativeBuffer? {
        guard range.lowerBound >= 0,
              let raw = gpui_buffer_slice(raw, range.lowerBound, range.count) else { return nil }
        return GPUINativeBuffer(adopting: raw)
    }

    /// 额外 retain 一份并返回原生指针，交给会接管这份引用的 C 函数（如 `gpui_buffer_wrap`）。
    /// 只想让 C 借用时直接传 `raw`。
    func retainedPointer() -> OpaquePointer {
        gpui_buffer_retain(raw)!
    }
}

/// 把 Swift 闭包放进 C 的 `context` 指针。
private final class ReleaseBox {
    private let body: @Sendable () -> Void
    init(_ body: @escaping @Sendable () -> Void) { self.body = body }
    func run() { body() }
}
