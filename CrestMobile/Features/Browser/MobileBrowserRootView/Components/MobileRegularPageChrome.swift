import SwiftUI

/// What a page beside the sidebar shows over itself: its credential prompt
/// under the field, its find bar and its element picker's bar. A page on its
/// own and each card of a split wear it alike.
struct MobileRegularPageChrome: ViewModifier {
    // MARK: - Variables

    let page: MobileBrowserPage?
    let browser: BrowserStore
    /// Whether the page is the one the window's keys and menus act on, which
    /// one card of a split is.
    var isPageActive = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserInteractionCapabilities) private var capabilities

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                if let page {
                    MobilePageCredentialChrome(page: page, browser: browser, hasRoomBesideField: true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let page, page.isFindPresented {
                    BrowserFindBar(
                        port: BrowserFindPort(page: page), capabilities: capabilities, isPageActive: isPageActive
                    )
                    .frame(maxWidth: MobileBrowserChromeLayout.regularFindMaximumWidth)
                    .padding(.horizontal, MobileBrowserChromeLayout.regularFindHorizontalPadding)
                    .padding(.top, MobileBrowserChromeLayout.regularFindTopPadding)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) {
                if let page, page.elementPicker.isActive {
                    BrowserElementPickerBar(picker: page.elementPicker)
                        .padding(.horizontal, MobileBrowserChromeLayout.regularFindHorizontalPadding)
                        .padding(.bottom, MobileBrowserChromeLayout.findFallbackBottomPadding)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(CrestMotion.toolbar.unlessReducingMotion(reduceMotion), value: page?.isFindPresented == true)
            .animation(
                CrestMotion.toolbar.unlessReducingMotion(reduceMotion), value: page?.elementPicker.isActive == true)
    }
}
