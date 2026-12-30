import SwiftUI

/// One tab in the sidebar, on every shell.
///
/// The row owns the state a tab row has to keep between events — hover and
/// the rename in flight — and hands everything else to `BrowserSidebarTabRowConfiguration`. What differs
/// between a pointer shell and a touch one is read from
/// `BrowserInteractionCapabilities` rather than from which target compiled
/// the file, so the two shells share this row instead of a resemblance.
struct BrowserSidebarTabRow: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let tab: TabStateModel
    let context: BrowserSidebarListContext
    /// Set by the container that nests this row inside a split group. See
    /// `BrowserSidebarTabRowConfiguration.isSplitGroupMember`.
    var isSplitGroupMember = false
    /// The part of a split's one row the tab takes on a touch shell, or nil
    /// for a row with the sidebar's width to itself. See
    /// `BrowserSidebarTabRowConfiguration.splitShare`.
    var splitShare: BrowserSidebarSplitShare? = nil

    @Environment(\.sidebarSpacePresentation) private var spacePresentation
    @Environment(\.sidebarRecycledRowOffset) private var recycledRowOffset
    @Environment(\.browserSidebarSelectionStage) private var selectionStage
    /// The card the row draws itself as, where its list stands its tabs as
    /// cards.
    @Environment(\.browserTabCard) private var card
    @State private var isHovering = false
    @State private var renameRequest: BrowserTabRuntimeAssignment?
    @State private var iconRequest: BrowserTabRuntimeAssignment?
    @State private var draftTitle = ""

    var body: some View {
        let configuration = self.configuration
        let interaction = self.interaction
        let statusSource = BrowserTabStatusSource(
            tabID: tab.id, context: context, canAct: { configuration.isCurrentAndUnlocked })
        let statusMarks =
            configuration.isLoaded
            ? BrowserTabStatus.marks(of: statusSource)
            : BrowserTabStatus.unloadedMarks(of: statusSource)
        BrowserSidebarTabRowContent(
            configuration: configuration,
            interaction: interaction
        )
        .modifier(
            BrowserSidebarTabRowSurface(
                configuration: configuration,
                interaction: interaction,
                statusMarks: statusMarks
            )
        )
        .browserTabPreviewSource(.tab(tab), in: context, isPointerOver: isHovering)
        .modifier(
            BrowserTabStatusBadgeHost(
                tab: statusSource,
                precomputedMarks: statusMarks
            )
        )
        .modifier(BrowserSidebarCarriedRow(tabID: tab.id))
        .environment(\.browserDragCard, dragPicture)
        .onChange(of: runtimeAssignment) { _, assignment in
            // A list's cell that shows the next tab in the same place, as
            // when the tab above it closes, is still under the pointer: the
            // pointer never left it, so nothing would say it is there again.
            if recycledRowOffset == nil, isHovering { isHovering = false }
            guard renameRequest != assignment else { return }
            cancelTitleEditing()
            iconRequest = nil
        }
        .onChange(of: recycledRowOffset) {
            // A list's cell that moves elsewhere in the list has left the
            // pointer behind.
            if isHovering { isHovering = false }
        }
        .modifier(
            SidebarSpaceRoleCleanupModifier(
                isAvailable: configuration.isAvailableForDisplay,
                hasPendingActions: hasPendingActions,
                cancel: {
                    cancelTitleEditing()
                    iconRequest = nil
                }
            )
        )
    }

    /// Whether a rename or an icon choice is under way, which the row's view
    /// holds until it ends.
    private var hasPendingActions: Bool {
        renameRequest != nil || iconRequest != nil
    }

    /// What the row draws from: its own tab, whether its window shows that
    /// tab, and whether the tab holds a page.
    private var configuration: BrowserSidebarTabRowConfiguration {
        BrowserSidebarTabRowConfiguration(
            tab: tab,
            context: context,
            isSelected: context.shows(tab.id),
            isLoaded: context.isLoaded(tab.id),
            isSplitGroupMember: isSplitGroupMember,
            splitShare: splitShare,
            card: card,
            spacePresentation: spacePresentation
        )
    }

    /// The whole card a drag carries, also from a pile, which shows a strip of
    /// it. Nil for a row, whose drag draws its own.
    private var dragPicture: BrowserDragCard? {
        guard let card = card?.whole else { return nil }
        return BrowserDragCard { [tab, context] in
            BrowserSidebarTabRowPicture(tab: tab, context: context, card: card).frame(width: card.width)
        }
    }

    private var hoverBinding: Binding<Bool> {
        Binding {
            isHovering
        } set: { next in
            if isHovering != next { isHovering = next }
        }
    }

    private var interaction: BrowserSidebarTabRowInteractionContext {
        BrowserSidebarTabRowInteractionContext(
            isHovering: hoverBinding,
            isRenaming: isRenaming,
            draftTitle: $draftTitle,
            isChoosingIcon: iconPresentation,
            activate: activate,
            beginRenaming: beginRenaming,
            beginChangingIcon: beginChangingIcon,
            setEmojiIcon: setRequestedTabEmoji,
            resetIcon: clearRequestedTabIcon,
            commitTitle: commitTitle,
            cancelTitleEditing: cancelTitleEditing,
            dismissFromAuxiliaryClick: dismissFromAuxiliaryClick
        )
    }

    private func activate() {
        guard configuration.isCurrentAndUnlocked else { return }
        // The lift and this button recognise simultaneously — deliberately, or
        // the button would suppress the lift — so the release that ends a
        // reorder also arrives here. Reject it rather than opening the tab that
        // was just moved.
        guard !sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        context.press(tab.id)
    }

    private func beginRenaming() {
        guard configuration.isCurrentAndUnlocked else { return }
        selectionStage?.willEditRow?(tab.id)
        draftTitle = tab.shownTitle
        renameRequest = runtimeAssignment
    }

    private func beginChangingIcon() {
        guard configuration.isCurrentAndUnlocked else { return }
        selectionStage?.willEditRow?(tab.id)
        iconRequest = runtimeAssignment
    }

    private var iconPresentation: Binding<Bool> {
        Binding {
            iconRequest == runtimeAssignment
                && configuration.isAvailableForDisplay
        } set: { isPresented in
            if isPresented {
                beginChangingIcon()
            } else {
                iconRequest = nil
            }
        }
    }

    private func setRequestedTabEmoji(_ emoji: String) {
        guard let request = iconRequest,
            request == runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        context.browser.setTabEmojiIcon(
            emoji,
            for: request.tabID,
            matching: configuration.assignment
        )
    }

    private func clearRequestedTabIcon() {
        guard let request = iconRequest,
            request == runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        context.browser.clearTabIcon(
            for: request.tabID,
            matching: configuration.assignment
        )
    }

    private func commitTitle() {
        guard let request = renameRequest else { return }
        renameRequest = nil
        guard request == runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        context.browser.setTabCustomTitle(
            draftTitle,
            for: request.tabID,
            matching: BrowserSpaceRuntimeAssignment(
                spaceID: request.spaceID,
                profileID: request.profileID
            )
        )
    }

    private func cancelTitleEditing() {
        guard renameRequest != nil else { return }
        draftTitle = tab.shownTitle
        renameRequest = nil
    }

    private func dismissFromAuxiliaryClick() {
        let configuration = self.configuration
        guard configuration.isCurrentAndUnlocked else { return }
        BrowserTabMiddleClickAction(for: tab.placement).perform(on: configuration)
    }

    private var isRenaming: Bool {
        renameRequest == runtimeAssignment
            && configuration.isAvailableForDisplay
    }

    private var runtimeAssignment: BrowserTabRuntimeAssignment {
        BrowserTabRuntimeAssignment(tabID: tab.id, spaceID: context.space.id, profileID: context.space.profileID)
    }
}

extension BrowserSidebarTabRow: @MainActor Equatable {
    /// Rows are equal when they stand for the same tab in the same place, as
    /// SwiftUI compares a view's inputs: a list that redraws leaves them be.
    static func == (lhs: BrowserSidebarTabRow, rhs: BrowserSidebarTabRow) -> Bool {
        lhs.tab === rhs.tab && lhs.context == rhs.context && lhs.isSplitGroupMember == rhs.isSplitGroupMember
            && lhs.splitShare == rhs.splitShare
    }
}
