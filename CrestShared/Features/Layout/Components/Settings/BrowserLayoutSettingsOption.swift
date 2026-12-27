import SwiftUI

/// A switch in the editor's settings column, with its name and, under it,
/// what it does.
struct BrowserLayoutSettingsOption: View {
    // MARK: - Variables

    let title: LocalizedStringResource
    let note: LocalizedStringResource?
    let isOn: Binding<Bool>

    // MARK: - Initializers

    init(title: LocalizedStringResource, note: LocalizedStringResource?, isOn: Binding<Bool>) {
        self.title = title
        self.note = note
        self.isOn = isOn
    }

    /// The switch `control` of `setting`, which `session` turns.
    init(setting: LayoutPieceSetting, control: LayoutSwitchControl, session: any BrowserLayoutEditing) {
        self.init(
            title: setting.title, note: setting.note,
            isOn: Binding(get: { control.isOn }, set: { _ in session.make(control.toggle, of: setting) }))
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.semibold)
                if let note {
                    Text(note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}
