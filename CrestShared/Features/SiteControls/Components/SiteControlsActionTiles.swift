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

/// What a tile's context menu offers: another action in its place, a move
/// to either side, leaving the row, the editor, and the default four.
struct SiteControlsTileMenu: View {
    let model: SiteControlsModel
    let slot: Int

    var body: some View {
        Group {
            Menu {
                ForEach(SiteControlActionGroup.all, id: \.self) { group in
                    let actions = model.offeredActions.filter { $0.group == group }
                    if !actions.isEmpty {
                        Section {
                            ForEach(actions) { action in
                                Button {
                                    model.place(action, in: slot)
                                } label: {
                                    Label {
                                        Text(action.title)
                                    } icon: {
                                        Image(systemName: action.symbol)
                                    }
                                }
                            }
                        } header: {
                            Text(group.title)
                        }
                    }
                }
                .crestMenuActionLabelStyle()
            } label: {
                Label("Replace With", systemImage: "arrow.left.arrow.right")
            }
            Button("Move Left", systemImage: "arrow.left") { move(by: -1) }
                .disabled(slot == 0)
            Button("Move Right", systemImage: "arrow.right") { move(by: 1) }
                .disabled(slot >= model.topActions.count - 1)
            Button("Remove from Actions", systemImage: "minus.circle") {
                guard model.topActions.indices.contains(slot) else { return }
                model.remove(model.topActions[slot].action)
            }
            .disabled(model.topActions.count < 2)
            Divider()
            Button("Edit Actions…", systemImage: "pencil") { model.editActions(selecting: slot) }
            Button("Reset to Default", systemImage: "arrow.uturn.backward") { model.resetActions() }
        }
        .crestMenuActionLabelStyle()
    }

    /// Moves the tile one slot along, its neighbor taking its place.
    private func move(by offset: Int) {
        let actions = model.core.state.siteControlTopActions.actions
        let target = slot + offset
        guard actions.indices.contains(target) else { return }
        model.move(actions[slot], to: target)
    }
}
