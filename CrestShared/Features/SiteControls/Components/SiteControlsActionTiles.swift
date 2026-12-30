import SwiftUI

/// One action as a tile: only its symbol, since the person chose it, with
/// its full title as help for a pointer that rests on it, and the keys that
/// run it, which a slot chosen in the editor does not. A tile
/// whose state is on wears Crest blue.
struct SiteControlsActionTile: View {
    let item: SiteControlsModel.ActionItem
    let height: CGFloat
    var slotNumber: Int?
    var isSelected = false
    let action: () -> Void

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        Button(action: action) {
            Image(systemName: item.symbol)
                .font(.system(size: metrics.actionGlyphSize, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .overlay(alignment: .topLeading) {
                    if let slotNumber {
                        Text(verbatim: "\(slotNumber)")
                            .font(.system(size: 9, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? CrestBrandTheme.accentText : .secondary)
                            .padding(.leading, CrestSpacing.small - 1)
                            .padding(.top, CrestSpacing.extraSmall + 1)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(
            CrestChromeButtonStyle(
                controlSize: nil, cornerRadius: metrics.cardRadius,
                tint: item.isOn || isSelected ? CrestBrandTheme.accentText : nil)
        )
        .siteControlsCard()
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous)
                    .strokeBorder(CrestBrandTheme.accent, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .disabled(!item.state.isAvailable && slotNumber == nil)
        .commandHelp(slotNumber == nil ? item.action.command : nil, titled: String(localized: item.title))
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(item.isOn ? Text("On") : Text(verbatim: ""))
        .accessibilityAddTraits(item.isOn ? .isSelected : [])
    }
}
