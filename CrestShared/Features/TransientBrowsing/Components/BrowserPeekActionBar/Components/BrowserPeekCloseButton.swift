import SwiftUI

/// Closes a Peek: an X on a disc of glass, as tall as the controls beside it.
/// Close Tab's keys close it, as what stands in front of the tab.
struct BrowserPeekCloseButton: View {
    let accessibilityLabel: LocalizedStringResource
    var style = BrowserPeekControlStyle.actionBar
    let dismiss: () -> Void

    @Environment(\.browserShortcuts) private var shortcuts

    var body: some View {
        Button(action: dismiss) {
            Label("Close", systemImage: "xmark")
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                .frame(width: style.height, height: style.height)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .crestGlass(in: .circle)
        .keyboardShortcut(shortcuts?.keyboardShortcut(for: .closeTabOrWindow))
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityIdentifier("peek-close-control")
        .commandHelp(.closeTabOrWindow, titled: String(localized: accessibilityLabel))
    }
}

#if DEBUG
    #Preview("Component") {
        BrowserPeekCloseButton(accessibilityLabel: "Close Peek", dismiss: {}).padding()
    }
#endif
