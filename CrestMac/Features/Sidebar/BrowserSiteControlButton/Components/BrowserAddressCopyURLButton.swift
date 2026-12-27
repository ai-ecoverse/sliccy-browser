import SwiftUI

/// Copy Page Link where the layout puts it in the address field: it copies the
/// page's cleaned link, and waits while the page has none to copy.
struct BrowserAddressCopyURLButton: View {
    let page: BrowserPage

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
        .disabled(page.live.documentURL == nil)
        .accessibilityLabel(Text(BrowserLayoutPart(.copyPageLink).title))
        .accessibilityIdentifier("browser-address-copy-url")
        .commandHelp(.copyPageLink, titled: String(localized: BrowserLayoutPart(.copyPageLink).title))
    }

    private func copy() {
        guard page.copyPageLink() else { return }
        BrowserNoticeCenter.shared.post(.urlCopied)
    }
}
