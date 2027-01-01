import UIKit
import WebKit

/// The web view a phone shows pages in. Above the keyboard it shows Crest's
/// form strip, when the page gives it one, in place of WebKit's own bar.
final class MobilePageWebView: WKWebView, WebKitWarnedWebView {
    // MARK: - Static Variables

    /// Brings the focused field into what the page has left of the window, if
    /// it stands outside that and fits in it.
    private static let revealFocusedField = """
        const field = document.activeElement;
        if (!field || field === document.body || !document.hasFocus()) return;
        const frame = field.getBoundingClientRect();
        if (frame.top >= 0 && frame.bottom <= innerHeight) return;
        if (frame.height >= innerHeight) return;
        const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
        field.scrollIntoView({ block: "center", behavior: still ? "auto" : "smooth" });
        """

    // MARK: - Variables

    /// The strip shown above the keyboard while a field is being edited, or
    /// nil for WebKit's own bar.
    var formAccessory: UIView? {
        didSet {
            guard oldValue !== formAccessory else { return }
            reloadInputViews()
        }
    }

    // visionOS shows no bar above its keyboard.
    #if !os(visionOS)
        override var inputAccessoryView: UIView? {
            formAccessory ?? super.inputAccessoryView
        }
    #endif

    weak var fraudWarning: WebKitFraudWarning?

    /// Watches the document that just came for WebKit bringing it back to
    /// where it was left.
    private var returnObservation: NSKeyValueObservation?

    // MARK: - Initializers

    override init(frame: CGRect, configuration: WKWebViewConfiguration) {
        super.init(frame: frame, configuration: configuration)
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardDidShow), name: UIResponder.keyboardDidShowNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - Actions - Typing

    /// Shows a field at the end of the page that the keyboard covers. WebKit
    /// scrolls to a field before the page has made room for the keyboard, so
    /// it can't yet scroll that far.
    @objc private func keyboardDidShow() {
        guard window != nil else { return }
        callAsyncJavaScript(Self.revealFocusedField, in: nil, in: .defaultClient)
    }

    // MARK: - Actions - Warnings

    override func didAddSubview(_ subview: UIView) {
        super.didAddSubview(subview)
        fraudWarning?.added(subview)
    }

    override func willRemoveSubview(_ subview: UIView) {
        super.willRemoveSubview(subview)
        fraudWarning?.willRemove(subview)
    }

    // MARK: - Actions - Returning

    /// Keeps a document that comes back at its top clear of the bar over it.
    /// WebKit brings one back by the insets it was left under, so the first
    /// lines of one left under no bar would stand under a bar at the top.
    func documentDidCommit() {
        returnObservation = scrollView.observe(\.contentOffset) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.documentMoved() }
        }
    }

    /// The first finger or trackpad to move the document, or its return, ends
    /// the watch.
    private func documentMoved() {
        guard !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating else {
            returnObservation = nil
            return
        }
        let top = -scrollView.contentInset.top
        let offset = scrollView.contentOffset.y
        guard offset > top, offset <= 0, !scrollView.isScrollAnimating else { return }
        returnObservation = nil
        scrollView.contentOffset.y = top
    }
}
