import SwiftUI

/// One direction of page history: the chevron, and the stack behind it.
struct BrowserSidebarNavigationHistoryControl: View {
    let direction: BrowserSidebarNavigationControl
    let port: BrowserSidebarNavigationPort
    let metrics: BrowserSidebarNavigationControlMetrics

    var body: some View {
        Button(action: navigate) {
            Image(systemName: direction.systemImage)
                .font(metrics.historySymbolFont)
        }
        .accessibilityLabel(Text(direction.accessibilityLabel))
        .accessibilityIdentifier(direction.accessibilityIdentifier)
        .disabled(!direction.isAvailable(port))
        .commandHelp(direction.command)
        .modifier(BrowserPlatformNavigationHistoryMenuModifier(direction: direction, port: port))
    }

    private func navigate() {
        direction.navigate(port)
    }
}
