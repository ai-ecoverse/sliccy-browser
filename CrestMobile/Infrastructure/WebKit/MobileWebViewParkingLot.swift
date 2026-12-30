import UIKit
import WebKit

/// Holds web views behind the browser, in a window, where iOS keeps them
/// running and rendering, for the DevTools port's clients and for shortcuts.
/// A page's own card takes its web view back by adding it to itself.
@MainActor
final class MobileWebViewParkingLot {
    // MARK: - Variables

    private var view: UIView?

    // MARK: - Actions - Parking

    func park(_ webViews: [WKWebView]) {
        guard let lot = lot() else { return }
        for webView in webViews where webView.window == nil {
            webView.frame = lot.bounds
            lot.addSubview(webView)
        }
    }

    /// Gives `webView` back, unless a card took it already.
    func unpark(_ webView: WKWebView) {
        guard let view, webView.superview === view else { return }
        webView.removeFromSuperview()
    }

    func empty() {
        for parked in view?.subviews ?? [] { parked.removeFromSuperview() }
        view?.removeFromSuperview()
        view = nil
    }

    private func lot() -> UIView? {
        if let view, view.window != nil { return view }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first else {
            return nil
        }
        let lot = UIView(frame: window.bounds)
        lot.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        lot.isUserInteractionEnabled = false
        lot.alpha = 0.01
        lot.accessibilityElementsHidden = true
        window.insertSubview(lot, at: 0)
        view = lot
        return lot
    }
}
