import SwiftUI

/// A split in the tab strip: one segment for each of its tabs, side by side
/// as the split shows them, or stacked down a rail. Each segment brings its
/// own tab forward, closes it and offers its tab's menu; the split's own
/// menu, round its segments, separates or closes the whole split, as its
/// header's does in the sidebar.
///
/// Across a bar the split leads its tabs with its stacked icons inside its
/// outline, as its header does in the sidebar: under the pointer a chevron
/// takes their place, which collapses the split to its tabs' favicons, and
/// opens it again.
struct BrowserLayoutSplitChip: View {
    // MARK: - Static Variables

    /// How strongly a split the window doesn't show wears its colour.
    private static let restingTintOpacity = 0.5

    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let row: SidebarRow
    let isRail: Bool
    /// Whether the focused segment takes the window's selection, which
    /// glides to and from it, rather than drawing its own.
    var glidesSelection = false
    /// How the bar's open tabs share its room, for a split across a bar.
    var fit: LayoutStripFit?
    /// Tells the strip a tab of it is closing, so the chips keep their
    /// widths while the pointer stays on it.
    var willClose: () -> Void = {}
    /// Hears a tab chosen, as the popover that lists the split goes then.
    var didChoose: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the split's menu is changing of it, in a popover.
    @State private var editedField: BrowserLayoutChipEdits.Field?
    /// Where the split stands, which its popovers open from.
    @State private var opening = BrowserLayoutAnchor()

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if let fit {
                across(fit)
            } else {
                Group {
                    if isRail {
                        VStack(spacing: 2) { segments(fit: nil) }
                    } else {
                        HStack(spacing: 2) { segments(fit: nil) }
                    }
                }
                .padding(2)
                // Round its segments, two points out.
                .background { outline(cornerRadius: BrowserLayoutPlan.chipRadius + 2, lineWidth: 1) }
            }
        }
        .background { BrowserLayoutAnchorHost(anchor: opening) }
        .modifier(
            BrowserLayoutChipEditor(
                edits: .split(row.id, in: space, of: model.browser), field: $editedField, anchor: opening)
        )
        .contextMenu { groupMenu }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: choices.shownTitle))
    }

    /// The split's outline, in the colour the person gave it, stronger while
    /// the window shows the split.
    private func outline(cornerRadius: CGFloat, lineWidth: CGFloat) -> some View {
        let color =
            choices.tint.map { $0.color.opacity(isShown ? 1 : Self.restingTintOpacity) }
            ?? (isShown ? CrestColor.shownGroupBorder : CrestColor.subtleBorder)
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(color, lineWidth: lineWidth)
    }

    /// The menu the split's header offers in the sidebar.
    @ViewBuilder private var groupMenu: some View {
        if let window = model.browser.windowModel {
            BrowserSidebarMenu(
                subject: .split(row.id, firstMemberID: row.members.first),
                context: BrowserSidebarListContext.layout(
                    of: space, window: window, in: model, interaction: model.sidebarInteraction),
                assignment: BrowserSpaceRuntimeAssignment(space: space),
                editing: BrowserSidebarMenuEditing(
                    rename: { editedField = .name }, changeIcon: { editedField = .icon },
                    changeColor: { editedField = .color }))
        }
    }

    /// What the split's header knows and acts through in the sidebar.
    private var configuration: BrowserSidebarSplitGroupRowConfiguration? {
        model.browser.windowModel.map { window in
            BrowserSidebarSplitGroupRowConfiguration(
                sidebarInteraction: model.sidebarInteraction, groupID: row.id,
                members: row.members.compactMap { space.shownTab($0) },
                context: .layout(of: space, window: window, in: model, interaction: model.sidebarInteraction),
                spacePresentation: nil)
        }
    }

    /// Closes a split of open tabs, as a middle click on its header does in
    /// the sidebar.
    private func dismissFromMiddleClick() {
        guard let configuration, configuration.canClose else { return }
        willClose()
        configuration.closeSplit()
    }

    /// The split across a bar: its stacked icons, then its tabs at the
    /// strip's share, or as favicons while it is collapsed, in its outline.
    private func across(_ fit: LayoutStripFit) -> some View {
        HStack(spacing: BrowserLayoutPlan.gutter) {
            BrowserLayoutSplitDeck(
                model: model, space: space, row: row, isCollapsed: isCollapsed, toggle: toggleCollapse
            )
            .frame(width: fit.least)
            .modifier(BrowserPlatformRowAuxiliaryClickModifier(perform: dismissFromMiddleClick))
            segments(fit: fit)
        }
        .padding(.horizontal, fit.bandInset)
        // Within the chips' height, as every piece keeps to its row.
        .background { outline(cornerRadius: BrowserLayoutPlan.chipRadius, lineWidth: 1.5) }
        .animation(CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), value: isCollapsed)
    }

    private func segments(fit: LayoutStripFit?) -> some View {
        ForEach(row.members, id: \.self) { tabID in
            if let tab = space.shownTab(tabID) {
                BrowserLayoutSplitSegment(
                    model: model, space: space, tab: tab, isRail: isRail,
                    isFocused: model.browser.selectedTabID(in: space.id) == tabID, glidesSelection: glidesSelection,
                    showsTitle: fit.map { $0.showsTitles && !isCollapsed } ?? true,
                    height: fit == nil ? nil : BrowserLayoutGrid.plateHeight, willClose: willClose,
                    didChoose: didChoose
                )
                .frame(width: fit.map { CGFloat(isCollapsed ? $0.least : $0.share) })
                // Each tab stands inside the split's row, which lifts whole.
                .modifier(BrowserLayoutStripRow.member(tabID))
            }
        }
    }

    /// What the person chose for the split, as the core resolved it.
    private var choices: SplitGroupState {
        space.splitGroups.first { $0.id == row.id } ?? .unchosen(row.id)
    }

    /// Whether the person collapsed the split to its tabs' favicons.
    private var isCollapsed: Bool { choices.isCollapsedToIcons }

    private func toggleCollapse() {
        // A press that lifted the split, or let go of a lift, chooses nothing.
        guard !model.sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        model.browser.setSplitGroupCollapsedToIcons(
            !isCollapsed, groupID: row.id, matching: BrowserSpaceRuntimeAssignment(space: space))
    }

    /// Whether the window shows this split.
    private var isShown: Bool {
        guard let shown = model.browser.windowModel?.shownTabIDs else { return false }
        return row.members.contains { shown.contains($0) }
    }
}
