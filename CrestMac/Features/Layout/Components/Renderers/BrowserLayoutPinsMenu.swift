import SwiftUI

/// A More menu's row for the pinned tabs: a submenu of the shown Space's
/// pins, each of which shows its page. A locked Space's pins are never
/// listed, and a pin chosen after its Space locks or leaves the window does
/// nothing.
struct BrowserLayoutPinsMenu: View {
    // MARK: - Variables

    let folded: BrowserLayoutFoldedPiece

    private var model: BrowserRootModel { folded.context.model }

    // MARK: - Actions - Presentation

    var body: some View {
        let assignment = model.browser.shownSpace.map(BrowserSpaceRuntimeAssignment.init(space:))
        let open = assignment.flatMap {
            model.browser.presentedUnlockedSpace(matching: $0, accessController: model.spaceAccess)
        }
        let pins = open?.shownPins ?? []
        Menu {
            Group {
                ForEach(pins) { tab in
                    Button(tab.shownTitle, systemImage: folded.part.symbol) {
                        guard let assignment,
                            model.browser.presentedUnlockedSpace(
                                matching: assignment, accessController: model.spaceAccess) != nil
                        else { return }
                        model.browser.selectTab(tab.id)
                        model.pages.select()
                    }
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            Label(folded.title, systemImage: folded.part.symbol)
        }
        .disabled(pins.isEmpty)
    }
}
