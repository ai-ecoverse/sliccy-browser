import SwiftUI

/// A selected tab row as it looks, for a selection that carries the row with
/// it: the row's content without a surface under it, and without anything
/// the row itself answers, registers or says to VoiceOver. For a tab that
/// stands as a card it is the whole card, without the ring of the shown tab.
struct BrowserSidebarTabRowPicture: View {
    // MARK: - Variables

    let tab: TabStateModel
    let context: BrowserSidebarListContext
    var isSplitGroupMember = false
    /// The part of a split's one row the picture is of, or nil for any other
    /// row.
    var splitShare: BrowserSidebarSplitShare? = nil
    /// The card the picture is of, or nil for a row.
    var card: BrowserTabCard? = nil

    @Environment(\.sidebarSpacePresentation) private var spacePresentation

    var body: some View {
        let configuration = BrowserSidebarTabRowConfiguration(
            tab: tab, context: context, isSelected: card == nil, isLoaded: context.isLoaded(tab.id),
            isSplitGroupMember: isSplitGroupMember, splitShare: splitShare, card: card,
            spacePresentation: spacePresentation)
        let statusSource = BrowserTabStatusSource(tabID: tab.id, context: context, canAct: { false })
        let statusMarks =
            configuration.isLoaded
            ? BrowserTabStatus.marks(of: statusSource)
            : BrowserTabStatus.unloadedMarks(of: statusSource)
        BrowserSidebarTabRowContent(configuration: configuration, interaction: interaction)
            .modifier(
                BrowserSidebarTabRowBand(
                    configuration: configuration, isHovering: .constant(false), statusMarks: statusMarks)
            )
            .modifier(BrowserTabStatusBadgeHost(tab: statusSource, precomputedMarks: statusMarks))
            .environment(\.browserSidebarRowLook, .ink)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Answers nothing: the row the picture is of does.
    private var interaction: BrowserSidebarTabRowInteractionContext {
        BrowserSidebarTabRowInteractionContext(
            isHovering: .constant(false), isRenaming: false, draftTitle: .constant(""),
            isChoosingIcon: .constant(false), activate: {}, beginRenaming: {}, beginChangingIcon: {},
            setEmojiIcon: { _ in }, resetIcon: {}, commitTitle: {}, cancelTitleEditing: {},
            dismissFromAuxiliaryClick: {})
    }
}
