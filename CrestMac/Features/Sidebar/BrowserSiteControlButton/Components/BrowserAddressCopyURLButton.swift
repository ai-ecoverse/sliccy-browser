import SwiftUI

/// Copy Page Link where the layout puts it in the address field: it runs the
/// window's command, and waits while the command can't run.
struct BrowserAddressCopyURLButton: View {
    @Environment(\.browserWindowCommands) private var windowCommands

    var body: some View {
        Button(action: copy) {
            Image(systemName: "link")
                .font(
                    .system(
                        size: BrowserTabTrailingControlMetrics.pointer.glyphSize,
                        weight: .medium
                    )
                )
                .frame(
                    width: BrowserSiteControlMetrics.triggerSize.width,
                    height: BrowserSiteControlMetrics.triggerSize.height
                )
                .contentShape(.rect)
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: BrowserSiteControlMetrics.triggerSize
            )
        )
        .foregroundStyle(.secondary)
        .disabled(windowCommands?.actions.canPerform(.copyPageLink) != true)
        .accessibilityLabel(Text(BrowserLayoutPart(.copyPageLink).title))
        .accessibilityIdentifier("browser-address-copy-url")
        .commandHelp(.copyPageLink, titled: String(localized: BrowserLayoutPart(.copyPageLink).title))
    }

    private func copy() {
        windowCommands?.actions.perform(.copyPageLink)
    }
}
