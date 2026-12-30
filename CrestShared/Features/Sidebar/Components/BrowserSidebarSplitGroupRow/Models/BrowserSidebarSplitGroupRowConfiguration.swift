import SwiftUI

/// Everything a split-group row is told, and the answers that follow from it.
///
/// Gathered once so the container's parts stay small and the group's rules —
/// which member is focused, where a drop beside the run lands, whether the
/// Space will accept a mutation at all — live in one place rather than in each
/// of them.
@MainActor
struct BrowserSidebarSplitGroupRowConfiguration {
    // MARK: - Variables

    let sidebarInteraction: BrowserSidebarInteractionState
    let groupID: UUID
    let members: [TabStateModel]
    let context: BrowserSidebarListContext
    /// The Space the row was drawn for, as it stood then. An action checks it
    /// against the live Space, so a row drawn before a profile was replaced
    /// can never act for the replacement.
    let assignment: BrowserSpaceRuntimeAssignment
    /// The member the window shows, and the only row that takes the selection
    /// accent. `nil` while the group is not presented at all.
    let focusedMemberID: UUID?
    var spacePresentation: SidebarSpacePresentation? = nil
    /// The text size the row draws at.
    let textSize: DynamicTypeSize
    /// Whether one row has room to tap each of the split's tabs, which a
    /// pointer needs no room for.
    let fitsOneRow: Bool

    var spaceID: UUID { assignment.spaceID }
    var profileID: UUID { assignment.profileID }
    var browser: BrowserStore { context.browser }
    var spaceAccess: BrowserSpaceAccessController { context.spaceAccess }
    var capabilities: BrowserInteractionCapabilities { context.capabilities }

    var metrics: BrowserSidebarSplitGroupRowMetrics {
        capabilities.splitGroupRowMetrics
    }

    /// The member rows' own profile, which the container reads for the header
    /// inset it borrows rather than chooses.
    var tabRowMetrics: BrowserSidebarTabRowMetrics {
        capabilities.tabRowMetrics
    }

    /// Puts the header's glyph in the same column as the member rows'
    /// favicons: a member carries this same leading inset, and both sit inside
    /// the container's padding.
    var headerLeadingInset: CGFloat {
        tabRowMetrics.contentLeadingInset
    }

    var runtimeAssignment: BrowserSplitGroupRuntimeAssignment {
        BrowserSplitGroupRuntimeAssignment(
            groupID: groupID,
            spaceID: spaceID,
            profileID: profileID
        )
    }

    /// What a person chose for the split, as the core resolved it. Reading it
    /// observes the Space's splits.
    var choices: SplitGroupState {
        context.space.splitGroups.first { $0.id == groupID } ?? .unchosen(groupID)
    }

    var shownTitle: String { choices.shownTitle }
    var emojiIcon: String? { choices.displayEmojiIcon }
    var tint: BrandColor? { choices.tint }

    /// Whether the sidebar shows the split as one row of its tabs side by
    /// side: as the person chose for it, or as Compact Splits says. A row too
    /// narrow to tap its tabs in lists them whatever they chose, and keeps
    /// the choice for when it is wider.
    var isCompact: Bool {
        fitsOneRow && (choices.isCompact ?? (BrowserDeviceAppearanceStore.shared.compactSplits && !needsWholeRows))
    }

    /// Whether the text is so large that a name needs a whole row of a touch
    /// screen's list.
    private var needsWholeRows: Bool { metrics.alwaysShowsChevron && textSize.isAccessibilitySize }

    /// The Space's look as the sidebar draws it, for the folder surface the
    /// split wears, or nil for a row drawn for a Space the sidebar no longer
    /// shows.
    var displayBranding: SpaceBranding? {
        guard let spacePresentation else { return context.space.settings.look }
        return spacePresentation.assignment == assignment ? spacePresentation.branding : nil
    }

    /// The size of one row's chevron, which it keeps in the header of a split
    /// whose chevron always shows.
    var chevronSize: CGFloat { metrics.headerGlyphSize * 0.6 * BrowserSidebarDensity.current.contentScale }

    /// The column a chevron that always shows is centered in, from where the
    /// split's content starts. Its touch target starts in front of the
    /// content, at the sidebar's edge, so the column leaves out as much of the
    /// target at the far end and has the same middle.
    var chevronColumn: CGFloat {
        capabilities.minimumHitTarget - 2 * (BrowserSidebarMetrics.layerInset + BrowserSidebarMetrics.containerPadding)
    }

    /// How far a chevron that always shows moves in past the folders around
    /// the split, whose tabs start `folderIndent` further in: no further than
    /// keeps it beside the first tab, since its lane takes the rest.
    func chevronIndent(past folderIndent: CGFloat) -> CGFloat {
        max(0, folderIndent - metrics.chevronLane)
    }

    /// Selecting any member presents the whole split, so the container reads as
    /// presented whenever the window shows one of its members.
    var isPresented: Bool { focusedMemberID != nil }

    /// The run is uniform by construction — the normalizer clears any member
    /// whose placement or folder drifts from the head's — so the head answers
    /// for the whole group.
    var placement: TabPlacement {
        members.first?.placement ?? .current
    }

    var folderID: UUID? {
        members.first?.folderID
    }

    /// A split of open tabs closes; one the session keeps does not.
    var canClose: Bool { !placement.isDurable }

    var dragItem: BrowserSplitGroupDragItem {
        BrowserSplitGroupDragItem(
            groupID: groupID,
            spaceID: spaceID,
            profileID: profileID,
            memberTabIDs: members.map(\.id)
        )
    }

    var reorderContext: BrowserSidebarReorderContext {
        BrowserSidebarReorderContext(
            browser: browser,
            spaceAccess: spaceAccess,
            state: sidebarInteraction.sidebarReorderState
        )
    }

    /// Inactive pages retain their normal control appearance while commands
    /// remain guarded by the live selected Space below.
    var isAvailableForDisplay: Bool {
        guard let spacePresentation else { return isCurrentAndUnlocked }
        return spacePresentation.isAvailable(matching: assignment) && holdsMembers
    }

    /// Every mutation this row offers is refused unless the window shows the
    /// Space the row was drawn for, unlocked, and the Space still holds the
    /// group.
    var isCurrentAndUnlocked: Bool {
        context.isCurrent(assignment) && holdsMembers
    }

    private var holdsMembers: Bool {
        members.contains { context.space.tabs.contains($0.id) }
    }

    // MARK: - Initializers

    init(
        sidebarInteraction: BrowserSidebarInteractionState, groupID: UUID, members: [TabStateModel],
        context: BrowserSidebarListContext, spacePresentation: SidebarSpacePresentation?,
        textSize: DynamicTypeSize = .large, fitsOneRow: Bool = true
    ) {
        self.sidebarInteraction = sidebarInteraction
        self.groupID = groupID
        self.members = members
        self.context = context
        assignment = context.assignment
        focusedMemberID = members.first { context.shows($0.id) }?.id
        self.spacePresentation = spacePresentation
        self.textSize = textSize
        self.fitsOneRow = fitsOneRow
    }

    // MARK: - Actions - Layout

    /// The least width a row needs to be able to tap each of `count` tabs side
    /// by side, inside folders whose tabs start `folderIndent` further in, or
    /// nil where a pointer presses them.
    static func leastWidth(
        ofOneRowWith count: Int, past folderIndent: CGFloat, capabilities: BrowserInteractionCapabilities
    ) -> CGFloat? {
        let metrics = capabilities.splitGroupRowMetrics
        guard metrics.alwaysShowsChevron else { return nil }
        return CGFloat(count) * capabilities.minimumHitTarget + max(metrics.chevronLane, folderIndent)
            + 2 * (BrowserSidebarMetrics.layerInset + BrowserSidebarMetrics.containerPadding)
    }

    // MARK: - Actions - Closing

    /// Closes every tab of the split together, where it closes at all.
    func closeSplit() {
        guard canClose, isCurrentAndUnlocked else { return }
        let choice = SplitGroupMenuChoice(
            workspaceID: browser.family.workspaceID, spaceID: assignment.spaceID, groupID: groupID,
            action: .closeSplit)
        browser.choose(.splitGroupMenuChoice(choice), matching: assignment)
    }
}

struct BrowserSplitGroupRuntimeAssignment: Equatable, Sendable {
    let groupID: UUID
    let spaceID: UUID
    let profileID: UUID

    var spaceAssignment: BrowserSpaceRuntimeAssignment {
        BrowserSpaceRuntimeAssignment(spaceID: spaceID, profileID: profileID)
    }
}

struct BrowserSidebarSplitGroupRowInteractionContext {
    let isRenaming: Bool
    let draftTitle: Binding<String>
    let isChoosingIcon: Binding<Bool>
    let tint: Binding<BrandColor>
    /// Lists the split's tabs under its header, or puts them back into one
    /// row.
    let toggleCollapse: () -> Void
    let closeSplit: @MainActor () -> Void
    let beginRenaming: () -> Void
    let beginChangingIcon: () -> Void
    let beginChangingTint: () -> Void
    let setEmojiIcon: (String) -> Void
    let resetIcon: () -> Void
    let commitTitle: () -> Void
    let cancelTitleEditing: () -> Void
    let resetTint: () -> Void
}
