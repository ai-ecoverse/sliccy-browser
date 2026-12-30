import SwiftUI

/// A setting's control with a word about its value, such as "Customized",
/// before it, or under it in a row too narrow for both. The word keeps its
/// place while it doesn't apply, so the control never moves.
struct CrestSettingNotedControl<Control: View>: View {
    // MARK: - Variables

    let note: Text
    let applies: Bool
    @ViewBuilder let control: Control

    // MARK: - Actions - Drawing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: CrestSettingRowMetrics.controlSpacing) {
                shownNote
                control
            }
            VStack(alignment: .trailing, spacing: CrestSpacing.extraSmall) {
                control
                shownNote
            }
        }
    }

    private var shownNote: some View {
        note
            .font(CrestTypography.metadata)
            .foregroundStyle(CrestColor.textSecondary)
            .lineLimit(1)
            .opacity(applies ? 1 : 0)
            .accessibilityHidden(true)
    }
}

#if DEBUG
    #Preview("Beside and under") {
        @Previewable @State var level = 1
        Form {
            CrestSettingRow("Blocking") {
                CrestSettingNotedControl(note: Text(verbatim: "Customized"), applies: true) {
                    Picker("Blocking", selection: $level) {
                        Text(verbatim: "Off").tag(0)
                        Text(verbatim: "Balanced").tag(1)
                        Text(verbatim: "Strict").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }.crestSettingsForm().frame(width: 320, height: 200)
    }
#endif
