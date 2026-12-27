import SwiftUI

/// The look More Customization edits: every change is one of the core's edits,
/// and every gallery the core's, for a setup draft and a live Space alike.
@MainActor
struct BrowserCrestStudioContext {
    // MARK: - Variables

    let branding: Binding<SpaceBranding>
    /// The look each setting goes back to.
    let defaults: SpaceBranding
    /// The look the galleries are drawn from: while a drag runs, the one it
    /// started from, so their tiles hold still.
    let galleryLook: SpaceBranding
    /// The part of the crest whose galleries show.
    let step: CrestStudioStep

    var value: SpaceBranding { branding.wrappedValue }

    /// The galleries of the step.
    var galleries: [CrestPartGallery] { galleryLook.galleries(at: step) }

    /// The color of the sidebar's text.
    var textColor: CrestSettingValue<SpaceTextColorMode> {
        setting(\.textColorMode) { .textColorEdit(TextColorEdit(mode: $0)) }
    }

    /// The figure the crest draws in place of its own heraldic one, which it
    /// keeps.
    var charge: CrestSettingValue<CrestCharge?> {
        setting(\.crest.charge) { .crestChargeEdit(CrestChargeEdit(charge: $0, symbol: nil)) }
    }

    /// How the crest's figures stand.
    var arrangement: CrestSettingValue<CrestChargeLayout> {
        setting(\.crest.chargeLayout) {
            .crestPartEdit(CrestPartEdit(option: .crestArrangementOption(CrestArrangementOption(arrangement: $0))))
        }
    }

    // MARK: - Actions - Galleries

    /// The tiles of `part`'s gallery, or none where the step has none of it.
    func tiles(of part: CrestPart) -> [CrestPartTile] {
        galleries.first { $0.part == part }?.tiles ?? []
    }

    // MARK: - Actions - Settings

    /// The number `slider` moves.
    func number(_ slider: BrowserCrestStudioLookSlider) -> CrestSettingValue<Double> {
        setting(slider.path) { .lookNumberEdit(LookNumberEdit(number: slider.number, value: $0)) }
    }

    /// The setting the look holds at `path`, changed by the core's own `edit`.
    private func setting<Value: Equatable>(
        _ path: KeyPath<SpaceBranding, Value>, edit makeEdit: @escaping (Value) -> SpaceLookEdit
    ) -> CrestSettingValue<Value> {
        CrestSettingValue(
            Binding(get: { value[keyPath: path] }, set: { edit(makeEdit($0)) }), default: defaults[keyPath: path])
    }

    // MARK: - Mutators

    /// Makes `edit` to the look, as the core applies it.
    func edit(_ edit: SpaceLookEdit) {
        branding.wrappedValue = value.edited(by: edit)
    }
}

struct BrowserCrestStudioSlider: View {
    @Environment(\.crestStudioEditingChanged) private var editingChanged
    let title: LocalizedStringKey
    let value: CrestSettingValue<Double>
    var range: ClosedRange<Double> = 0...1
    var readout: CrestSettingSliderReadout = .percent

    var body: some View {
        CrestSettingSlider(
            title, value: value, range: range, readout: readout,
            onEditingChanged: editingChanged.callAsFunction
        )
    }
}

extension EnvironmentValues {
    @Entry var crestStudioEditingChanged = BrowserCrestStudioEditingAction()
}

struct BrowserCrestStudioEditingAction {
    var update: (Bool) -> Void = { _ in }

    func callAsFunction(_ editing: Bool) { update(editing) }
}

struct BrowserCrestStudioChoice<Artwork: View>: View {
    let title: String
    let selected: Bool
    let select: () -> Void
    @ViewBuilder var artwork: Artwork

    var body: some View {
        CrestSelectableCard(isSelected: selected, accessibilityLabel: Text(title), density: .compact, action: select) {
            VStack(spacing: CrestSpacing.extraSmall) {
                artwork.frame(width: 64, height: 58)
                // Every tile keeps room for two lines, so a long name wraps
                // where the tile is narrow and the tiles in a row stay even.
                Text(title).font(.caption).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center)
                    .frame(minHeight: 30, alignment: .top)
            }
        }
    }
}
