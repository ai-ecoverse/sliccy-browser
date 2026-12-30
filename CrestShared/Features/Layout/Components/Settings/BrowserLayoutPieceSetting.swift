import SwiftUI

/// One setting of the piece picked in the layout editor, in its column: the
/// core says what it is called, what it says, the control that shows it and
/// what each change does.
struct BrowserLayoutPieceSetting: View {
    // MARK: - Static Variables

    /// The most options that fit across the column at its own size; more
    /// stand smaller.
    private static let mostLargeOptions = 5
    /// The most arrangements a line of the column shows with their whole names.
    private static let arrangementsPerLine = 3

    // MARK: - Variables

    let row: LayoutPieceRow
    let piece: LayoutPiece
    let session: any BrowserLayoutEditing

    private var setting: LayoutPieceSetting { row.setting }

    // MARK: - Actions - Presentation

    var body: some View {
        switch row.control {
        case .layoutSwitchControl(let control):
            BrowserLayoutSettingsOption(setting: setting, control: control, session: session)
        case .layoutChoiceControl(let control): choice(control)
        case .layoutNumberControl(let control):
            BrowserLayoutSettingsSection(title: setting.title, readout: Self.percent(control)) { slider(control) }
        case .layoutSizeControl(let size): BrowserLayoutSizeSetting(size: size, piece: piece, session: session)
        case .layoutGroupButtonsControl(let control):
            BrowserLayoutGroupButtonsSetting(control: control, piece: piece, session: session)
        case .layoutArrangementControl(let control): arrangements(control.offers)
        case .layoutJoiningControl: BrowserLayoutJoiningSetting(setting: setting, piece: piece, session: session)
        case .layoutFieldButtonsControl(let control):
            BrowserLayoutFieldButtonsSetting(setting: setting, control: control, field: piece, session: session)
        }
    }

    /// The options side by side, and under them the number the chosen one
    /// leaves to a person, or who a share is with.
    private func choice(_ control: LayoutChoiceControl) -> some View {
        let options = control.options
        return BrowserLayoutSettingsSection(
            title: setting.title, readout: control.readout ?? control.amount.map(Self.percent)
        ) {
            Picker(
                selection: Binding(
                    get: { options.firstIndex(where: \.isSelected) },
                    set: { index in index.map { session.make(options[$0].choose, of: setting) } })
            ) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].title).tag(Optional(index))
                }
            } label: {
                Text(setting.title)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(options.count > Self.mostLargeOptions ? .small : .large)
            if let amount = control.amount { slider(amount) }
            if let beside = control.beside {
                note(Text("Of the room left beside \(Text(beside.title))."))
            }
        }
    }

    /// The number, over the core's range for it in its steps.
    @ViewBuilder private func slider(_ control: LayoutNumberControl) -> some View {
        let number = control.number
        let value = Binding(
            get: { control.value },
            set: { session.make([SetAppearanceNumber(number: number, value: $0)], of: control.setting) })
        if let step = number.step {
            Slider(value: value, in: number.minimum...number.maximum, step: step) { Text(control.setting.title) }
                .labelsHidden()
        } else {
            Slider(value: value, in: number.minimum...number.maximum) { Text(control.setting.title) }
                .labelsHidden()
        }
    }

    /// The ways a group's buttons may share their room, each as a picture of
    /// it over its name, no more to a line than leave the names whole, and how
    /// they stand where it makes no difference.
    private func arrangements(_ offers: [LayoutSplitOffer]) -> some View {
        BrowserLayoutSettingsSection(title: setting.title) {
            if !offers.isEmpty {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: CrestSpacing.small),
                        count: min(offers.count, Self.arrangementsPerLine)),
                    spacing: CrestSpacing.small
                ) {
                    ForEach(offers, id: \.split) { offer in
                        BrowserLayoutSplitTile(offer: offer) { session.arrange(piece, as: offer.split) }
                    }
                }
            }
            if let text = setting.note { note(Text(text)) }
        }
    }

    // MARK: - Actions - Parts

    private func note(_ text: Text) -> some View {
        text
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private static func percent(_ control: LayoutNumberControl) -> String {
        control.value.formatted(.percent.precision(.fractionLength(0)))
    }
}
