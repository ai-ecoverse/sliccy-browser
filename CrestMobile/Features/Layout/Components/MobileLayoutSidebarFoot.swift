import SwiftUI

/// The lines of a sidebar's layout under the pages of its Spaces, and the
/// bottom group of the system's column beside it. While rows are picked, the
/// buttons that act on them stand in their place.
struct MobileLayoutSidebarFoot: View {
    // MARK: - Variables

    let arrangement: MobileSideArrangement
    let pickBar: MobileTabPickBar?
    /// How far the lines stand off the sidebar's bottom edge.
    let bottomInset: CGFloat

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(MobileOpenFolder.self) private var openFolder

    /// Whether anything stands under the tabs, rather than all of it in the
    /// system's column.
    private var holdsRoom: Bool {
        !arrangement.parts.foot.isEmpty || pickBar != nil && !controlPlacement.movesControlsToToolbar
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if let pickBar, !controlPlacement.movesControlsToToolbar {
                    pickBar
                        .padding(.horizontal, CrestSpacing.medium)
                        .transition(.opacity)
                } else {
                    MobileLayoutSideLines(
                        items: arrangement.parts.foot, isRail: arrangement.isRail, grid: arrangement.grid,
                        wearsGlass: !arrangement.isRail, context: arrangement.pieces
                    )
                    .environment(\.spacePickerStandsOverList, true)
                    .transition(.opacity)
                }
            }
            .animation(CrestMotion.contentState.unlessReducingMotion(reduceMotion), value: pickBar != nil)
            .padding(.vertical, holdsRoom ? CrestSpacing.small : 0)
            .padding(.bottom, holdsRoom ? bottomInset : 0)
            if controlPlacement.movesControlsToToolbar {
                Color.clear
                    .frame(height: 0)
                    .accessibilityHidden(true)
                    .toolbar { toolbarItems }
                    .mobileOrnamentInk()
                    // The system's toolbar stands above an open tab group,
                    // whose ground covers the controls anywhere else.
                    .disabled(openFolder.isOpen)
            }
        }
    }

    // MARK: - Actions - Drawing

    @ToolbarContentBuilder private var toolbarItems: some ToolbarContent {
        if let pickBar {
            pickBar.toolbarItems(placement: controlPlacement.spaceControlsPlacement)
        } else {
            MobileLayoutColumnItems(
                pieces: arrangement.column?.lower ?? [], placement: controlPlacement.spaceControlsPlacement,
                context: arrangement.pieces)
            if controlPlacement.standsInOrnament, !arrangement.pieces.isArranging {
                ForEach(arrangement.ornamentKeeps, id: \.self) { command in
                    ToolbarItem(placement: controlPlacement.spaceControlsPlacement) {
                        MobileLayoutButton(command: command, form: .column, context: arrangement.pieces)
                    }
                }
            }
        }
    }
}
