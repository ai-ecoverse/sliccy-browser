import SwiftUI

/// iPadOS and iPhone keep a history control's menu as a SwiftUI context menu,
/// which UIKit presents from a long press or a secondary click.
struct BrowserPlatformNavigationHistoryMenuModifier: ViewModifier {
    let direction: BrowserSidebarNavigationControl
    let port: BrowserSidebarNavigationPort

    func body(content: Content) -> some View {
        content.contextMenu {
            BrowserNavigationHistoryMenu(direction: direction, port: port)
        }
    }
}
