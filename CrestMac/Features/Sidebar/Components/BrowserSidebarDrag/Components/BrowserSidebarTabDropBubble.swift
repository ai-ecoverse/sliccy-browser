import SwiftUI

/// The bubble under a tab carried over another tab's row: the lit part's
/// picture and the name of what letting go there makes, so the parts the
/// pointer lies over never have to be read under it.
struct BrowserSidebarTabDropBubble: View {
    let part: BrowserSidebarTabDrop.Part

    var body: some View {
        HStack(spacing: CrestSpacing.small) {
            BrowserSidebarTabDropPartPicture(part: part)
            Text(part.label.text)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .contentTransition(.opacity)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, CrestSpacing.medium)
        .padding(.vertical, CrestSpacing.extraSmall + CrestSpacing.extraExtraSmall)
        .background {
            CrestSurfaceLayer(shape: Capsule(style: .continuous))
                .overlay { Capsule(style: .continuous).strokeBorder(CrestColor.subtleBorder, lineWidth: 0.5) }
        }
        .crestElevation(.dragged)
        .fixedSize()
    }
}
