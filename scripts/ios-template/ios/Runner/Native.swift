import UIKit

@MainActor
func registerNativeServices(_ messenger: GPUIMessenger, root: UIViewController) {
    messenger.setMethodHandler("device") { [weak root, unowned messenger] method, _ in
        switch method {
        case "info":
            let device = UIDevice.current
            return .string("\(device.model) · \(device.systemName) \(device.systemVersion)")
        case "share":
            // Swift 主动向 MoonBit 请求分享文本，再呈现系统面板。
            guard case .string(let text) = try await messenger.send("summary", .null),
                  let root, root.view.window != nil, root.presentedViewController == nil else {
                throw GPUIChannelError("share_unavailable")
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = root.view
            let rect = root.view.safeAreaLayoutGuide.layoutFrame
            sheet.popoverPresentationController?.sourceRect = CGRect(x: rect.midX, y: rect.maxY - 40, width: 1, height: 1)
            return await withCheckedContinuation { result in
                sheet.completionWithItemsHandler = { _, completed, _, _ in
                    result.resume(returning: .bool(completed))
                }
                root.present(sheet, animated: true)
            }
        default:
            throw GPUIChannelError("not_implemented", method)
        }
    }

    messenger.setStreamHandler("orientation") { [weak root] _ in
        GPUIEvents.latest { sink in
            let center = NotificationCenter.default
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            let emit: () -> Void = { [weak root] in
                let orientation = UIDevice.current.orientation
                let landscape = orientation.isValidInterfaceOrientation
                    ? orientation.isLandscape : (root?.view.window?.windowScene?.interfaceOrientation.isLandscape ?? false)
                sink.yield(.string(landscape ? "横屏" : "竖屏"))
            }
            let observer = center.addObserver(forName: UIDevice.orientationDidChangeNotification,
                                              object: nil, queue: .main) { _ in emit() }
            sink.onTermination = { _ in
                center.removeObserver(observer)
                Task { @MainActor in UIDevice.current.endGeneratingDeviceOrientationNotifications() }
            }
            emit()
        }
    }
}
