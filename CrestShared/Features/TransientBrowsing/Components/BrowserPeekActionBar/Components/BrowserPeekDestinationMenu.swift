import SwiftUI

struct BrowserPeekDestinationMenu: View {
    // MARK: - Variables

    let browser: BrowserStore
    let selectedSpace: BrowserSpaceIdentity?
    var style = BrowserPeekControlStyle.actionBar
    let openInSpace: (BrowserSpaceRuntimeAssignment) -> Void

    var body: some View {
        Menu {
            BrowserTransientSpaceMenuRows(browser: browser, select: openInSpace)
        } label: {
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .frame(width: style.menuWidth, height: style.height)
                .contentShape(.rect)
        }
        .labelStyle(.titleAndIcon)
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
        .accessibilityLabel("Choose Destination Space")
        .accessibilityValue(Text(selectedSpace?.name ?? "Space"))
        .accessibilityIdentifier("peek-space-picker")
        .help("Open in another Space")
    }
}

#if DEBUG
    #Preview("Component") {
        let browser = BrowserStore.preview()
        BrowserPeekDestinationMenu(browser: browser, selectedSpace: browser.shownSpace?.identity, openInSpace: { _ in })
            .padding()
    }
#endif
