import SwiftUI

// MARK: - Types

/// What every page of a Space pager draws beyond its own Space, as a
/// layout's pieces: as `key` changes, every page takes a new root, those
/// beside the shown one too, so a swipe never slides in a page drawn for an
/// old layout. The Mac's pager reads the key as it updates, so a new one
/// updates it even where nothing else it is handed changes: a value handed
/// down alone can leave it as it was.
@Observable final class BrowserSpacePagerPages {
    var key: Int?
}

/// Shared selection and accessibility contract; each input platform owns the
/// viewport motion without publishing a browsing-state change for every frame.
struct BrowserSpacePager<Content: View>: View {
    /// What every page draws beyond its own Space.
    var pages: BrowserSpacePagerPages?
    let spaces: [SpaceModel]
    let selectedSpaceID: UUID
    var isInteractionLocked = false
    /// The last Next or Previous Space step, which slides around the ends.
    var spaceStep: BrowserSpaceStep?
    /// Returns the actual selection so a refused request cannot leave native
    /// presentation waiting for a state change that will never arrive.
    let selectSpace: (UUID) -> UUID
    @ViewBuilder let content: (SpaceModel, Bool) -> Content

    var body: some View {
        #if os(macOS)
            platformPager
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Spaces")
                .accessibilityValue(
                    BrowserChromeAccessibility.spaceValue(spaces: spaces, selectedSpaceID: selectedSpaceID)
                )
                .accessibilityIdentifier("space-pager")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: selectAdjacentSpace(.next)
                    case .decrement: selectAdjacentSpace(.previous)
                    @unknown default: break
                    }
                }
                .accessibilityAction(named: "Previous Space") { selectAdjacentSpace(.previous) }
                .accessibilityAction(named: "Next Space") { selectAdjacentSpace(.next) }
        #else
            // Named, the scroll view is one element on touch, and VoiceOver
            // never reaches the tabs in it. Each Space's page has its own
            // name, and the switcher above says which one is open.
            platformPager
        #endif
    }

    private var platformPager: PlatformSpacePager<Content> {
        #if os(macOS)
            PlatformSpacePager(
                pages: pages,
                spaces: spaces,
                selectedSpaceID: selectedSpaceID,
                isInteractionLocked: isInteractionLocked,
                spaceStep: spaceStep,
                selectSpace: selectSpace,
                content: content
            )
        #else
            PlatformSpacePager(
                spaces: spaces,
                selectedSpaceID: selectedSpaceID,
                isInteractionLocked: isInteractionLocked,
                selectSpace: selectSpace,
                content: content
            )
        #endif
    }

    private func selectAdjacentSpace(_ direction: AdjacentDirection) {
        guard !isInteractionLocked,
            let spaceID = BrowserChromeAccessibility.adjacentSpaceID(
                spaces: spaces, selectedSpaceID: selectedSpaceID,
                direction: direction)
        else { return }
        _ = selectSpace(spaceID)
    }
}
