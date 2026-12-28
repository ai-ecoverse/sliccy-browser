import SwiftUI

/// The bubble a tooltip is drawn in: a control's name and its keys on one
/// line, and under them why it is off now, if it says why.
struct CrestTooltipBubble: View {
    // MARK: - Static Variables

    /// The room around the bubble its shadow falls in.
    static let margin = CrestElevation.panel.radius * 2 + CrestElevation.panel.y

    // MARK: - Variables

    let tooltip: CrestTooltip
    /// The edge beside the control, which the bubble grows from.
    let growsFrom: UnitPoint

    @State private var isShown = false

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.extraExtraSmall) {
            HStack(spacing: CrestSpacing.small) {
                Text(verbatim: tooltip.title)
                    .font(CrestTypography.note)
                CrestKeyCaps(caps: tooltip.caps, size: .compact)
            }
            if let reason = tooltip.reason {
                Text(verbatim: reason)
                    .font(CrestTypography.metadata)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, CrestSpacing.small)
        .padding(.vertical, CrestSpacing.extraSmall)
        .crestFloatingFlyoutStyle(in: .rect(cornerRadius: CrestRadius.compact))
        .crestElevation(.panel)
        .scaleEffect(isShown ? 1 : CrestMotion.entranceScale, anchor: growsFrom)
        .opacity(isShown ? 1 : 0)
        .padding(Self.margin)
        .accessibilityHidden(true)
        .onAppear { CrestMotion.perform(.surface) { isShown = true } }
    }
}

#if DEBUG
    #Preview("Tooltips") {
        let caps = [KeyCap(text: "⇧", name: .shift), KeyCap(text: "⌘", name: .command), KeyCap(text: "C", name: nil)]
        VStack {
            CrestTooltipBubble(tooltip: CrestTooltip(title: "Copy Page Link", reason: nil, caps: caps), growsFrom: .top)
            CrestTooltipBubble(
                tooltip: CrestTooltip(title: "Copy Page Link", reason: "Open a page first", caps: caps),
                growsFrom: .top)
            CrestTooltipBubble(tooltip: CrestTooltip(title: "Reader", reason: nil, caps: []), growsFrom: .top)
        }
    }
#endif
