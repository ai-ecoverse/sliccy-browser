import SwiftUI

/// The tab group the person opened from its card, over the tab list it lies
/// in, as a folder opens on a Home Screen. One sidebar has at most one open.
///
/// The group grows out of its card and closes back into it. A drag that leaves
/// it goes on in the list below, so a group closed around a drag stays in
/// place, out of sight, until that drag is over.
@Observable
@MainActor
final class MobileOpenFolder {
    // MARK: - Types

    /// One opening of a group: the card it came from, and the list its panel
    /// scrolls.
    @MainActor
    struct Opening: Identifiable {
        nonisolated let id = UUID()
        let origin: BrowserFolderCardOrigin
        let list = MobileSidebarListState(scrollRegionID: UUID())
    }

    // MARK: - Variables

    private(set) var opening: Opening?
    /// Whether the group is open or opening, rather than on its way out.
    private(set) var isOpen = false
    /// Whether the group goes back into its card as it closes, rather than
    /// fading where it stands.
    private(set) var returnsToCard = true
    /// Whether the group has closed and only waits to be forgotten.
    private(set) var hasClosed = false

    /// The group as the lists under it know it.
    var group: BrowserOpenGroup? {
        opening.map {
            BrowserOpenGroup(groupID: $0.origin.folder.id, isOpen: isOpen, returnsToCard: returnsToCard)
        }
    }

    /// How a group opens and closes: as its plate grows into its panel, or as
    /// a fade while the system asks to reduce motion.
    var motion: Animation {
        UIAccessibility.isReduceMotionEnabled ? CrestMotion.reducedMotionFade : CrestMotion.plateMorph
    }

    // MARK: - Actions - Opening

    /// Opens the group whose card is `origin`, in place of any other.
    func open(_ origin: BrowserFolderCardOrigin) {
        withAnimation(motion) {
            opening = Opening(origin: origin)
            isOpen = true
            returnsToCard = true
            hasClosed = false
        }
    }

    // MARK: - Actions - Closing

    /// Closes the group into its card, or in place where it does not go back
    /// there.
    func close(returningToCard: Bool = true) {
        guard isOpen, let id = opening?.id else { return }
        returnsToCard = returningToCard
        withAnimation(motion, completionCriteria: .logicallyComplete) {
            isOpen = false
        } completion: { [weak self] in
            guard let self, opening?.id == id, !isOpen else { return }
            hasClosed = true
        }
    }

    /// Takes the group down at once, as when its Space locks or a page has
    /// come over it.
    func dismiss() {
        guard isOpen else { return }
        returnsToCard = false
        withoutAnimation {
            isOpen = false
            hasClosed = true
        }
    }

    /// Lets go of a group that has closed.
    func forget() {
        guard hasClosed else { return }
        withoutAnimation {
            opening = nil
            hasClosed = false
        }
    }

    private func withoutAnimation(_ changes: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, changes)
    }
}
