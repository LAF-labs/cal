import SwiftUI
import UIKit

/// Calls `onAttempt` when the person tries to dismiss the sheet while dismissal is disabled
/// (swipe down or a tap on the dimmed area with unsaved changes), so the sheet can ask
/// "Discard changes?". SwiftUI has no hook for this; we wrap the presentation controller's
/// delegate and forward everything else to SwiftUI's own delegate.
struct DismissAttemptObserver: UIViewRepresentable {
    var onAttempt: () -> Void

    func makeUIView(context: Context) -> ProbeView {
        let v = ProbeView()
        v.proxy.onAttempt = onAttempt
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.proxy.onAttempt = onAttempt
        view.install()
    }

    final class ProbeView: UIView {
        let proxy = DelegateProxy()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            install()
        }

        func install() {
            guard window != nil, let pc = presentingController()?.presentationController else { return }
            if pc.delegate !== proxy {
                proxy.original = pc.delegate
                pc.delegate = proxy
            }
        }

        private func presentingController() -> UIViewController? {
            var responder: UIResponder? = self
            while let r = responder {
                if let vc = r as? UIViewController {
                    var top = vc
                    while let parent = top.parent { top = parent }
                    return top
                }
                responder = r.next
            }
            return nil
        }
    }

    final class DelegateProxy: NSObject, UIAdaptivePresentationControllerDelegate {
        // Read from the nonisolated forwarding overrides; UIKit only calls them on the main thread.
        nonisolated(unsafe) weak var original: UIAdaptivePresentationControllerDelegate?
        var onAttempt: () -> Void = {}

        func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
            original?.presentationControllerDidAttemptToDismiss?(presentationController)
            onAttempt()
        }

        // Everything else goes to SwiftUI's delegate through `forwardingTarget(for:)`.

        nonisolated override func responds(to aSelector: Selector!) -> Bool {
            if super.responds(to: aSelector) { return true }
            return original?.responds(to: aSelector) ?? false
        }

        nonisolated override func forwardingTarget(for aSelector: Selector!) -> Any? {
            original?.responds(to: aSelector) == true ? original : nil
        }
    }
}
