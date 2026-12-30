import SwiftUI

/// The bar at the foot of the list while its rows are picked: Save, Group,
/// Move, Archive and More, as the core answers them for what is picked. It
/// takes the place of the list's own buttons in the same glass capsule, or as
/// items of the system toolbar where those stand in it.
struct MobileTabPickBar: View {
    // MARK: - Static Variables

    /// The bar's height, its capsule's room above and below the buttons
    /// included.
    static let height: CGFloat = 56

    // MARK: - Variables

    let context: BrowserSidebarListContext
    let sidebarInteraction: BrowserSidebarInteractionState
    let layoutDirection: LayoutDirection

    /// The buttons, always the same five in the same order.
    fileprivate var rows: [MenuRow] { BrowserSidebarPicks.bar(in: context)?.rows ?? [] }

    /// Runs a button's choice as a row's menu runs its own. The bar has no row
    /// to edit, and acts on no folder alone.
    fileprivate var host: BrowserSidebarMenuHost {
        BrowserSidebarMenuHost(
            context: context, assignment: context.assignment, layoutDirection: layoutDirection,
            allowsMultiSelection: context.capabilities.allowsMultiSelection,
            picksByTapping: context.capabilities.picksByTapping, sidebarInteraction: sidebarInteraction,
            editing: BrowserSidebarMenuEditing(rename: {}, changeIcon: {}), confirmDeletion: nil)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        let host = host
        HStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                CoreMenuRowControl(row: row, space: host.destination, choose: host.choose)
                    .frame(maxWidth: .infinity)
            }
        }
        .labelStyle(MobileTabPickBarLabelStyle())
        .menuStyle(.button)
        .buttonStyle(MobileSpaceUtilityButtonLabel.capsuleButtonStyle)
        .padding(CrestSpacing.extraSmall)
        .frame(height: Self.height)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pick-bar")
    }

    /// The buttons as items of a system toolbar at `placement`, the first
    /// folding into the bar's overflow menu last.
    @ToolbarContentBuilder
    func toolbarItems(placement: ToolbarItemPlacement) -> some ToolbarContent {
        ForEach(rows.indices, id: \.self) { index in
            ToolbarItem(placement: placement) {
                MobileTabPickBarItem(bar: self, index: index)
            }
            .collapsing(at: MobileBrowserControlPlacement.Rank(stepsBelowHighest: index))
        }
    }
}

/// One of the bar's buttons in a system toolbar. It reads its row itself, since
/// a toolbar does not make its items again as the picks change.
private struct MobileTabPickBarItem: View {
    let bar: MobileTabPickBar
    let index: Int

    var body: some View {
        let rows = bar.rows
        let host = bar.host
        if rows.indices.contains(index) {
            CoreMenuRowControl(row: rows[index], space: host.destination, choose: host.choose)
                .tint(.primary)
        }
    }
}

/// A picking button's icon over its title, as a tab bar sets them.
private struct MobileTabPickBarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: CrestSpacing.extraExtraSmall) {
            configuration.icon
                .font(CrestTypography.touchControlGlyph)
                .frame(height: 22)
            configuration.title
                .font(CrestTypography.compactMetadata.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // A bar's titles stop growing where a tab bar's do.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .frame(maxWidth: .infinity, minHeight: MobileTabPickBar.height - CrestSpacing.extraSmall * 2)
    }
}
