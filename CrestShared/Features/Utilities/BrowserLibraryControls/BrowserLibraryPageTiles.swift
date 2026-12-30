import SwiftUI

/// The Library's pages, as tiles above the row that picks what it lists:
/// each opens somewhere of its own, as the mark at its end says, and the
/// Library stays where it is. They stand apart from that row, since each is
/// a place to go rather than a filter. They are drawn at the size the
/// shell's input calls for, and a Library too narrow for the names shows
/// their symbols.
struct BrowserLibraryPageTiles: View {
    // MARK: - Variables

    /// The pages this shell's Library offers, in its order.
    let pages: [BrowserLibraryPage]
    let open: (BrowserLibraryPage) -> Void

    @Environment(\.browserInteractionCapabilities) private var capabilities

    /// The Space picker's track for this shell, with corners as round as
    /// the tabs'.
    private var style: CrestSpaceIconPickerStyle {
        capabilities.libraryControlTrack.rounded(CGFloat(BrowserDeviceAppearanceStore.shared.cornerRadius))
    }

    var body: some View {
        let style = style
        ViewThatFits(in: .horizontal) {
            tiles(showsTitles: true, style: style)
            tiles(showsTitles: false, style: style)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Library Pages")
    }

    // MARK: - Actions - Drawing

    private func tiles(showsTitles: Bool, style: CrestSpaceIconPickerStyle) -> some View {
        HStack(spacing: CrestSpacing.extraSmall) {
            ForEach(pages) { page in
                tile(page, showsTitle: showsTitles, style: style)
            }
        }
    }

    private func tile(_ page: BrowserLibraryPage, showsTitle: Bool, style: CrestSpaceIconPickerStyle) -> some View {
        Button {
            open(page)
        } label: {
            HStack(spacing: CrestSpacing.small) {
                Image(systemName: page.systemImage)
                    .accessibilityHidden(true)
                if showsTitle {
                    Text(page.title)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .fixedSize()
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .font(.callout)
            .padding(.horizontal, CrestSpacing.medium)
            .frame(maxWidth: .infinity, alignment: showsTitle ? .leading : .center)
            .frame(height: style.height)
            .contentShape(.rect)
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: nil, cornerRadius: style.cornerRadius(forHeight: style.height),
                showsRestingFill: true)
        )
        .commandHelp(page.command, fixed: page.fixedKeys, titled: String(localized: page.title))
        .accessibilityLabel(Text(page.title))
        .accessibilityIdentifier("library-page-\(page.name)")
    }
}

#if DEBUG
    #Preview("Pointer, every page") {
        BrowserLibraryPageTiles(pages: BrowserLibraryPage.all) { _ in }
            .frame(width: 280)
            .padding()
    }

    #Preview("Touch, Settings") {
        BrowserLibraryPageTiles(pages: [.settings]) { _ in }
            .environment(\.browserInteractionCapabilities, BrowserInteractionCapabilities(supportsTouch: true))
            .frame(width: 370)
            .padding()
    }

    #Preview("Narrow, symbols") {
        BrowserLibraryPageTiles(pages: BrowserLibraryPage.all) { _ in }
            .frame(width: 120)
            .padding()
    }
#endif
