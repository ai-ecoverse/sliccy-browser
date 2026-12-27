import SwiftUI

/// A choice among a few levels, which says "Customized" once the person changed
/// what its level set.
///
/// On the Mac the word keeps its place while hidden, so the picker never moves.
/// A phone has no room for both on the title's line, so the picker takes the
/// width under it there.
struct CrestCustomizedChoiceRow<Choices: View>: View {
    // MARK: - Variables

    let title: LocalizedStringKey
    let setting: CrestResettableSetting
    let note: Text
    let isCustomized: Bool
    /// The picker, without a style or a label of its own.
    @ViewBuilder let choices: Choices

    // MARK: - Body

    var body: some View {
        #if os(iOS)
            VStack(alignment: .leading, spacing: CrestSpacing.small) {
                CrestSettingRow(title, setting: setting, wrapsTitle: true) {
                    if isCustomized { customizedNote }
                }
                segments
            }
        #else
            CrestSettingRow(title, setting: setting) {
                CrestSettingNotedControl(note: note, applies: isCustomized) {
                    segments
                        .fixedSize()
                }
            }
        #endif
    }

    #if os(iOS)
        /// The picker says the same to VoiceOver as part of its value.
        private var customizedNote: some View {
            note
                .font(CrestTypography.metadata)
                .foregroundStyle(CrestColor.textSecondary)
                .accessibilityHidden(true)
        }
    #endif

    private var segments: some View {
        choices
            .pickerStyle(.segmented)
            .labelsHidden()
    }
}
