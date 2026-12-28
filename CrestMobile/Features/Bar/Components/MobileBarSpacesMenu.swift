import SwiftUI

/// The bar's Space button: the shown Space's crest, which lists the Spaces to
/// go to and adds a new one.
struct MobileBarSpacesMenu: View {
    // MARK: - Static Variables

    /// How large the shown Space's crest is, and the lock over a locked one.
    private static let crestSize: CGFloat = 20
    private static let lockSize: CGFloat = 5

    // MARK: - Variables

    let piece: BarPiece
    let context: MobileBarContext

    private var browser: BrowserStore { context.browser }

    var body: some View {
        Menu {
            Group {
                ForEach(browser.spaceGroups.flatMap { $0 }) { space in
                    Toggle(isOn: isShown(space)) {
                        BrowserSpaceIdentityLabel(space: space)
                    }
                }
                if !browser.isPrivateBrowsing {
                    Divider()
                    Button("New Space", systemImage: "plus") { context.run(context.window.addSpace) }
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            Label {
                Text(piece.title)
            } icon: {
                crest
            }
        }
        .menuStyle(.button)
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
        .accessibilityLabel(Text(piece.title))
        .accessibilityValue(browser.shownSpace?.identity.name ?? "")
    }

    /// The shown Space's crest, or the piece's own symbol while no Space
    /// shows.
    @ViewBuilder private var crest: some View {
        if let space = browser.shownSpace {
            BrowserSpaceSymbolArtwork(space: space, size: Self.crestSize, lockSize: Self.lockSize)
        } else {
            Image(systemName: piece.symbol)
        }
    }

    // MARK: - Actions

    /// Whether `space` is the shown one, which the system checks. Choosing it
    /// goes there.
    private func isShown(_ space: SpaceModel) -> Binding<Bool> {
        Binding {
            space.id == browser.selectedSpaceID
        } set: { _ in
            guard space.id != browser.selectedSpaceID else { return }
            context.run { context.window.selectSpace(space.id) }
        }
    }
}
