import SwiftUI

/// A split group as one sidebar row, on every shell: a grouped surface holding
/// the count affordance and one ordinary tab row per member.
///
/// The members are not a compact imitation of a tab row — they are
/// `BrowserSidebarTabRow`, the same view the rest of the list draws, so a split
/// reads as tabs that have been gathered rather than as a widget that replaced
/// them. The container carries what belongs to the group — presented, dragged,
/// dropped against, and the two ways a split ends — and each row carries what
/// belongs to its own tab. That division is what lets a group be one row to the
/// list while still letting a person focus, rename, unload, or close one pane.
///
/// What differs between a pointer shell and a touch one is read from
/// `BrowserInteractionCapabilities` rather than from which target compiled the
/// file, so the two shells share this row instead of a resemblance.
struct BrowserSidebarSplitGroupRow: View {
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    let groupID: UUID
    /// The members the sidebar shows in the row, in order.
    let members: [TabStateModel]
    let context: BrowserSidebarListContext

    @Environment(\.sidebarSpacePresentation) private var spacePresentation
    @Environment(\.browserSidebarSelectionGlide) private var selectionGlide
    /// The card the split draws itself as, where its list stands its tabs as
    /// cards.
    @Environment(\.browserTabCard) private var card
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.sidebarRowContentIndent) private var folderIndent
    @State private var renameRequest: BrowserSplitGroupRuntimeAssignment?
    @State private var iconRequest: BrowserSplitGroupRuntimeAssignment?
    @State private var tintRequest: BrowserSplitGroupRuntimeAssignment?
    @State private var draftTitle = ""
    /// Whether the row is wide enough to tap each of the split's tabs in one
    /// row.
    @State private var fitsOneRow = true

    var body: some View {
        let leastWidth = BrowserSidebarSplitGroupRowConfiguration.leastWidth(
            ofOneRowWith: members.count, past: folderIndent, capabilities: context.capabilities)
        Group {
            if let card {
                BrowserSplitTabCard(configuration: configuration, interaction: interaction, card: card)
            } else {
                BrowserSidebarSplitGroupRowContent(
                    configuration: configuration,
                    interaction: interaction
                )
                .modifier(
                    BrowserSidebarSplitGroupRowSurface(
                        configuration: configuration,
                        interaction: interaction
                    )
                )
            }
        }
        // The row is as wide listed as it is in one row, so what it shows never
        // changes the answer.
        .onGeometryChange(for: Bool.self) { proxy in
            leastWidth.map { proxy.size.width >= $0 } ?? true
        } action: { fits in
            fitsOneRow = fits
        }
        .crestPopover(isPresented: tintPresentation, arrowEdge: .trailing) {
            BrowserFolderColorPicker(
                color: interaction.tint,
                title: "Split View Color",
                showsReset: configuration.tint != nil,
                resetTitle: "Use Default Color",
                reset: interaction.resetTint
            )
            .presentationCompactAdaptation(.popover)
        }
        .onChange(of: configuration.runtimeAssignment) { _, assignment in
            guard renameRequest != assignment else { return }
            clearDeferredActions()
        }
        .modifier(
            SidebarSpaceRoleCleanupModifier(
                isAvailable: configuration.isAvailableForDisplay,
                hasPendingActions: hasPendingActions,
                cancel: clearDeferredActions
            )
        )
    }

    /// Whether a rename, an icon choice or a colour choice is under way,
    /// which the row's view holds until it ends.
    private var hasPendingActions: Bool {
        renameRequest != nil || iconRequest != nil || tintRequest != nil
    }

    private var configuration: BrowserSidebarSplitGroupRowConfiguration {
        BrowserSidebarSplitGroupRowConfiguration(
            sidebarInteraction: sidebarInteraction,
            groupID: groupID,
            members: members,
            context: context,
            spacePresentation: spacePresentation,
            textSize: textSize,
            fitsOneRow: fitsOneRow
        )
    }

    private var interaction: BrowserSidebarSplitGroupRowInteractionContext {
        BrowserSidebarSplitGroupRowInteractionContext(
            isRenaming: isRenaming,
            draftTitle: $draftTitle,
            isChoosingIcon: iconPresentation,
            tint: tintBinding,
            toggleCollapse: toggleCollapse,
            closeSplit: configuration.closeSplit,
            beginRenaming: beginRenaming,
            beginChangingIcon: beginChangingIcon,
            beginChangingTint: beginChangingTint,
            setEmojiIcon: setRequestedEmoji,
            resetIcon: clearRequestedIcon,
            commitTitle: commitTitle,
            cancelTitleEditing: cancelTitleEditing,
            resetTint: resetTint
        )
    }

    private var isRenaming: Bool {
        renameRequest == configuration.runtimeAssignment
            && configuration.isAvailableForDisplay
    }

    private func toggleCollapse() {
        guard configuration.isCurrentAndUnlocked, configuration.fitsOneRow else { return }
        // A selection on its way to one of the split's tabs would end where
        // the tab was, so it lands before the tabs move.
        selectionGlide?.land()
        configuration.browser.setSplitGroupCompact(
            !configuration.isCompact, groupID: groupID, matching: configuration.assignment)
    }

    private func beginRenaming() {
        guard configuration.isCurrentAndUnlocked else { return }
        draftTitle = configuration.shownTitle
        renameRequest = configuration.runtimeAssignment
    }

    private func commitTitle() {
        guard let request = renameRequest,
            request == configuration.runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        renameRequest = nil
        configuration.browser.setSplitGroupTitle(
            draftTitle,
            groupID: request.groupID,
            matching: request.spaceAssignment
        )
    }

    private func cancelTitleEditing() {
        draftTitle = configuration.shownTitle
        renameRequest = nil
    }

    private func beginChangingIcon() {
        guard configuration.isCurrentAndUnlocked else { return }
        iconRequest = configuration.runtimeAssignment
    }

    private func beginChangingTint() {
        guard configuration.isCurrentAndUnlocked else { return }
        tintRequest = configuration.runtimeAssignment
    }

    private var iconPresentation: Binding<Bool> {
        deferredPresentation(request: $iconRequest, begin: beginChangingIcon)
    }

    private var tintPresentation: Binding<Bool> {
        deferredPresentation(request: $tintRequest, begin: beginChangingTint)
    }

    private func deferredPresentation(
        request: Binding<BrowserSplitGroupRuntimeAssignment?>,
        begin: @escaping () -> Void
    ) -> Binding<Bool> {
        Binding {
            request.wrappedValue == configuration.runtimeAssignment
                && configuration.isAvailableForDisplay
        } set: { isPresented in
            if isPresented {
                begin()
            } else {
                request.wrappedValue = nil
            }
        }
    }

    private var tintBinding: Binding<BrandColor> {
        Binding {
            configuration.tint ?? .folderDefault
        } set: { tint in
            guard tintRequest == configuration.runtimeAssignment,
                configuration.isCurrentAndUnlocked
            else { return }
            configuration.browser.setSplitGroupTint(
                tint,
                groupID: configuration.groupID,
                matching: configuration.assignment
            )
        }
    }

    private func resetTint() {
        guard tintRequest == configuration.runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        configuration.browser.setSplitGroupTint(
            nil,
            groupID: configuration.groupID,
            matching: configuration.assignment
        )
    }

    private func setRequestedEmoji(_ emoji: String) {
        guard iconRequest == configuration.runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        configuration.browser.setSplitGroupEmojiIcon(
            emoji,
            groupID: configuration.groupID,
            matching: configuration.assignment
        )
    }

    private func clearRequestedIcon() {
        guard iconRequest == configuration.runtimeAssignment,
            configuration.isCurrentAndUnlocked
        else { return }
        configuration.browser.setSplitGroupEmojiIcon(
            nil,
            groupID: configuration.groupID,
            matching: configuration.assignment
        )
        iconRequest = nil
    }

    private func clearDeferredActions() {
        cancelTitleEditing()
        iconRequest = nil
        tintRequest = nil
    }
}

extension BrowserSidebarSplitGroupRow: @MainActor Equatable {
    /// Rows are equal when they stand for the same members in the same place,
    /// as SwiftUI compares a view's inputs: a list that redraws leaves them be.
    static func == (lhs: BrowserSidebarSplitGroupRow, rhs: BrowserSidebarSplitGroupRow) -> Bool {
        lhs.groupID == rhs.groupID && lhs.members.elementsEqual(rhs.members, by: ===) && lhs.context == rhs.context
    }
}
