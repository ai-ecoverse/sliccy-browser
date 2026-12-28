import SwiftUI

/// One button for the Spaces: the shown one's crest, which lists them all.
struct MobileLayoutSpacesMenu: View {
    // MARK: - Static Variables

    /// How large the shown Space's crest is, and the lock over a locked one.
    private static let crestSize: CGFloat = 24
    private static let lockSize: CGFloat = 6

    // MARK: - Variables

    let name: MobileLayoutPieceSummary
    /// Whether the menu ends as every held button's does. One inside another
    /// menu leaves that to it.
    var endsWithLayout = true
    let context: MobileLayoutPieceContext

    @Environment(\.spacePagerPresentation) private var pager

    private var browser: BrowserStore { context.browser }

    var body: some View {
        Menu {
            ForEach(browser.spaceGroups.flatMap { $0 }) { space in
                Toggle(isOn: isShown(space)) {
                    BrowserSpaceIdentityLabel(space: space)
                }
            }
            .crestMenuActionLabelStyle()
            if endsWithLayout { MobileLayoutMenuEnding(context: context) }
        } label: {
            Label {
                Text(name.title)
            } icon: {
                if let space = browser.shownSpace {
                    BrowserSpaceSymbolArtwork(space: space, size: Self.crestSize, lockSize: Self.lockSize)
                } else {
                    Image(systemName: name.symbol)
                }
            }
        }
        .menuStyle(.button)
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
        .accessibilityLabel(Text(name.title))
        .accessibilityValue(browser.shownSpace?.identity.name ?? "")
    }

    // MARK: - Actions

    /// Whether `space` is the shown one, which the system checks. Choosing it
    /// goes there.
    private func isShown(_ space: SpaceModel) -> Binding<Bool> {
        Binding {
            space.id == browser.selectedSpaceID
        } set: { _ in
            context.go(to: space.id, through: pager)
        }
    }
}
