import UIKit

@_cdecl("bench_swift_increment")
public func benchSwiftIncrement(_ value: Int32) -> Int32 { value &+ 1 }

@MainActor
func registerNativeServices(_ messenger: GPUIMessenger, root: UIViewController) {
    messenger.setBinaryHandler("echo") { $0 }
    messenger.setMethodHandler("bench") { method, argument in
        guard method == "echo" else { throw GPUIChannelError("not_implemented", method) }
        return argument
    }
}
