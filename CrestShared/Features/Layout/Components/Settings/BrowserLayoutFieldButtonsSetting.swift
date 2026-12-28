import SwiftUI

/// The buttons the address field picked in the layout editor holds at one of
/// its ends, in its column: each kept at the edge or shown on hover, and a
/// menu adding one there, by section, of the actions the core says the field
/// may still take.
struct BrowserLayoutFieldButtonsSetting: View {
    // MARK: - Variables

    let setting: LayoutPieceSetting
    let control: LayoutFieldButtonsControl
    let field: LayoutPiece
    let session: any BrowserLayoutEditing

    @Environment(\.browserInteractionCapabilities) private var capabilities

    // MARK: - Actions - Presentation

    var body: some View {
        let offers = session.offers(for: field)
        BrowserLayoutSettingsSection(title: setting.title) {
            VStack(alignment: .leading, spacing: CrestSpacing.small) {
                ForEach(control.buttons) { held in
                    heldRow(held)
                }
                Menu {
                    ForEach(offers, id: \.section) { section in
                        Menu(String(localized: section.section.title), systemImage: section.section.symbol) {
                            ForEach(section.actions.map { BrowserLayoutPart($0.command) }, id: \.self) { part in
                                Button(String(localized: part.title), systemImage: part.symbol) {
                                    guard let command = part.command else { return }
                                    session.hold(command, in: field, leads: control.lead)
                                }
                            }
                            .crestMenuActionLabelStyle()
                        }
                    }
                    .crestMenuActionLabelStyle()
                } label: {
                    Label("Add Button", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(offers.isEmpty)
            }
        }
    }

    // MARK: - Actions - A Held Button

    /// One button the field holds: what it is, whether it keeps its room or
    /// shows on hover, and a menu moving it to the field's other end or out.
    private func heldRow(_ held: LayoutHeldButton) -> some View {
        HStack(spacing: CrestSpacing.small) {
            Label {
                Text(held.part.title)
            } icon: {
                Image(systemName: held.part.symbol)
            }
            .fontWeight(.semibold)
            .lineLimit(1)
            Spacer(minLength: CrestSpacing.small)
            if capabilities.supportsHover {
                Picker(
                    "Shows",
                    selection: Binding(
                        get: { held.showsOnHover },
                        set: { session.set(held, leads: held.leads, showsOnHover: $0) })
                ) {
                    Text("Always").tag(false)
                    Text("On Hover").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }
            Menu {
                Group {
                    Button(
                        held.leads ? "Move to End" : "Move to Start",
                        systemImage: held.leads ? "arrow.forward.to.line" : "arrow.backward.to.line"
                    ) {
                        session.set(held, leads: !held.leads, showsOnHover: held.showsOnHover)
                    }
                    if held.command.button?.view.mayHide == true {
                        Toggle(
                            String(localized: LayoutPieceSetting.hidesButton.title), systemImage: "eye.slash",
                            isOn: Binding(
                                get: { held.hides }, set: { session.setHides(held.id, $0) }))
                    }
                    Button("Remove from Field", systemImage: "minus.circle", role: .destructive) {
                        session.remove(id: held.id)
                    }
                }
                .crestMenuActionLabelStyle()
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text("More for \(Text(held.part.title))"))
        }
    }
}
