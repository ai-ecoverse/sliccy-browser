import SwiftUI

/// Opens a tab using the hosting sidebar’s input and density preferences.
struct BrowserNewTabRow: View {
    let capabilities: BrowserInteractionCapabilities
    let action: () -> Void

    private var tabScale: Double { BrowserDeviceAppearanceStore.shared.tabSize }

    var body: some View {
        BrowserNewTabRowContent(
            capabilities: capabilities, action: action, tabScale: tabScale,
            hasBorders: BrowserDeviceAppearanceStore.shared.tabs.borders.bordersEveryTab
        )
        .disabled(!capabilities.opensNewTabs)
        .opacity(capabilities.opensNewTabs ? 1 : CrestOpacity.disabledControl)
    }
}
