import SwiftUI

// MARK: - Types

/// The trigger a history control's accessibility action opens its menu from.
@MainActor
final class BrowserNavigationHistoryMenuAnchor {
    weak var view: BrowserNavigationHistoryMenuTriggerView?
}

/// macOS hangs a history control's menu off an AppKit trigger rather than a
/// SwiftUI context menu, so the open menu stays AppKit's alone
/// (`BrowserNavigationHistoryMenuTriggerView` says why). Show Menu still opens
/// it for an accessibility client.
struct BrowserPlatformNavigationHistoryMenuModifier: ViewModifier {
    let direction: BrowserSidebarNavigationControl
    let port: BrowserSidebarNavigationPort

    @State private var anchor = BrowserNavigationHistoryMenuAnchor()

    func body(content: Content) -> some View {
        content
            .overlay {
                BrowserNavigationHistoryMenuTrigger(anchor: anchor, direction: direction, port: port)
                    .accessibilityHidden(true)
            }
            .accessibilityAction(.showMenu) { anchor.view?.presentMenuBelowControl() }
    }
}
