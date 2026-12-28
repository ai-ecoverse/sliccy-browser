import SwiftUI

/// What the selection answers once it has gathered into the pill: an arrow
/// toward its tab's row, beside the favicon the selection carries, and a
/// press that brings the row back into view.
struct SidebarListSelectorPress: View {
    // MARK: - Variables

    let pill: SidebarListSelectorPose.Pill
    let edge: VerticalEdge
    /// Whether the arrow turns to another edge, as a pill that goes from one
    /// edge to the other does.
    let turns: Bool
    /// How far past the pill a press still finds it, as a finger needs.
    var hitOutset: CGFloat = 0
    let press: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: press) {
            Image(systemName: "arrow.up")
                .font(.system(size: 11, weight: .semibold))
                .rotationEffect(.degrees(edge == .top ? 0 : 180))
                .animation(turns ? CrestMotion.selectionGlide : nil, value: edge)
                .frame(width: SidebarListSelectorPose.Pill.arrowWidth)
                .padding(.trailing, pill.inset)
                .frame(width: pill.size.width, height: pill.size.height, alignment: .trailing)
                .contentShape(Capsule().inset(by: -hitOutset))
        }
        .buttonStyle(SidebarListSelectorPressStyle(isHovering: isHovering))
        .modifier(BrowserSelectedTabRowAppearance(isSelected: true))
        .onHover { isHovering = $0 }
        .accessibilityLabel("Show selected tab")
        .accessibilityIdentifier("sidebar-selected-tab-pill")
    }
}

/// Tints the pill as the pointer rests on it, and again while pressed.
private struct SidebarListSelectorPressStyle: ButtonStyle {
    let isHovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if isHovering { Capsule().fill(CrestColor.hover) }
            }
            .background {
                if configuration.isPressed { Capsule().fill(CrestColor.hover) }
            }
    }
}
