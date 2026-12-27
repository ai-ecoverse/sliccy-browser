import SwiftUI

/// Puts a page's bar away as a finger scrolls down the page, and brings it
/// back as the page scrolls the other way, reaches its top or end, or gives way
/// to another. It goes on a view whose size doesn't follow the bar, since a
/// new size brings the bar back too.
struct MobileBarScrollWatch: ViewModifier {
    // MARK: - Types

    /// What a bar put away belongs to. Another one starts with its bar shown.
    private struct Setting: Equatable {
        let page: ObjectIdentifier?
        /// The same page, or nil while its bar stays.
        let watchedPage: ObjectIdentifier?
        /// The documents the page has shown. Not its address, which an endless
        /// page changes as it scrolls.
        let documents: Int
        let keyboard: MobileSoftwareKeyboard
        let size: CGSize
    }

    // MARK: - Variables

    let page: MobileBrowserPage?
    let isOn: Bool
    /// Whether nothing needs the bar to stay. Asked while drawing, so what it
    /// reads draws the watch again.
    let mayHide: () -> Bool
    /// Hides or shows the bar. Kept while the page is watched, so it speaks to
    /// the window's model rather than to a view.
    let setHidden: (Bool) -> Void

    @State private var reader = MobilePageScrollReader()
    @State private var size = CGSize.zero
    /// The software keyboard as the system last showed it.
    @State private var keyboard = MobileSoftwareKeyboard.hidden

    /// The page to watch, or nil while its bar stays.
    private var watchedPage: MobileBrowserPage? {
        isOn && !keyboard.coversScreen && mayHide() ? page : nil
    }

    // MARK: - Body

    func body(content: Content) -> some View {
        let watchedPage = watchedPage
        let setting = Setting(
            page: page.map(ObjectIdentifier.init), watchedPage: watchedPage.map(ObjectIdentifier.init),
            documents: page?.committedNavigationCount ?? 0, keyboard: keyboard, size: size)
        content
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                size = $0
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) {
                keyboard = MobileSoftwareKeyboard(notification: $0)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboard = .hidden
            }
            .onReceive(NotificationCenter.default.publisher(for: UIFocusSystem.didUpdateNotification)) { _ in
                if reader.keyboardFocusIsBesidePage { startOver(on: watchedPage) }
            }
            .onChange(of: setting, initial: true) { startOver(on: watchedPage) }
            .onDisappear { reader.stop() }
    }

    // MARK: - Actions

    /// Shows the bar, and watches `page` from there on.
    private func startOver(on page: MobileBrowserPage?) {
        setHidden(false)
        reader.read(page?.webView.scrollView, setHidden: setHidden)
    }
}
