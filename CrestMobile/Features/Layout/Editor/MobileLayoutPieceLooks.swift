import SwiftUI

/// The ways the picked piece can be drawn that only a window arranged by touch
/// offers, side by side among its settings.
struct MobileLayoutPieceLooks: View {
    // MARK: - Variables

    let place: MobileLayoutMap.Place
    let model: MobileWindowLayoutModel
    let appearance: DeviceAppearance

    // MARK: - Actions - Drawing

    var body: some View {
        let choices = MobileLayoutPieceChoice.all(for: place, model: model, appearance: appearance)
        if !choices.isEmpty {
            BrowserLayoutSettingsSection(title: LayoutPieceSetting.widgetLook.title) {
                Picker(selection: chosen(among: choices)) {
                    ForEach(choices.indices, id: \.self) { index in
                        Text(choices[index].title).tag(Optional(index))
                    }
                } label: {
                    Text(LayoutPieceSetting.widgetLook.title)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    private func chosen(among choices: [MobileLayoutPieceChoice]) -> Binding<Int?> {
        Binding {
            choices.firstIndex(where: \.isChosen)
        } set: { index in
            guard let index, !choices[index].isChosen else { return }
            choices[index].choose()
        }
    }
}
