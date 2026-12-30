import Foundation
import WebKit

/// The page that opened a window: its origin, and its Space's profile.
struct BrowserVaultOpener: Equatable, Sendable {
    let origin: String?
    let profileID: UUID
}

/// The windows pages opened, each with the page that opened it, which is what
/// lets a vault's lock popup share its opener's vault store. A window shares its
/// opener's user content controller, so its calls reach the opener's bridge;
/// this says who opened it.
@MainActor
final class BrowserVaultOpeners {
    // MARK: - Types

    private struct Opened {
        weak var window: WKWebView?
        let opener: BrowserVaultOpener
    }

    // MARK: - Static Variables

    static let shared = BrowserVaultOpeners()

    // MARK: - Variables

    private var opened: [ObjectIdentifier: Opened] = [:]

    // MARK: - Actions - Windows

    /// Remembers that the page `opener` describes opened `window`.
    func record(_ window: WKWebView, openedBy opener: BrowserVaultOpener) {
        opened = opened.filter { $0.value.window != nil }
        opened[ObjectIdentifier(window)] = Opened(window: window, opener: opener)
    }

    /// The page that opened `window`, or nil for one no page opened.
    func opener(of window: WKWebView) -> BrowserVaultOpener? {
        guard let found = opened[ObjectIdentifier(window)], found.window === window else { return nil }
        return found.opener
    }
}
