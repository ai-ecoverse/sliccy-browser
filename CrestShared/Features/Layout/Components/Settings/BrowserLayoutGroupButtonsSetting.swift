import SwiftUI

/// The buttons of the group picked in the layout editor, in its column: the
/// group drawn large, whose buttons a drag reorders and a click picks, and
/// once one is picked, what it does and whether it leaves the group while it
/// can't run.
struct BrowserLayoutGroupButtonsSetting: View {
    // MARK: - Variables

    let control: LayoutGroupButtonsControl
    let piece: LayoutPiece
    let session: any BrowserLayoutEditing

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutSettingsSection(title: LayoutPieceSetting.groupButtons.title) {
            VStack(alignment: .leading, spacing: CrestSpacing.small) {
                BrowserLayoutGroupPicture(piece: piece, picked: control.picked, session: session)
                if let button = piece.buttons.first(where: { $0.id == control.picked }) {
                    buttonRow(button)
                }
                if let hiding = control.hiding {
                    BrowserLayoutSettingsOption(setting: .hidesGroupButton, control: hiding, session: session)
                }
            }
        }
    }

    /// The picked button by name, with a menu moving it among the others, out
    /// to a place of its own, or out of the layout.
    private func buttonRow(_ button: LayoutPiece) -> some View {
        let index = piece.buttons.firstIndex { $0.id == button.id } ?? 0
        return HStack(spacing: CrestSpacing.small) {
            Label {
                Text(button.part.title)
            } icon: {
                Image(systemName: button.part.symbol)
            }
            .fontWeight(.semibold)
            .lineLimit(1)
            Spacer(minLength: CrestSpacing.small)
            Menu {
                Group {
                    Button("Move Earlier", systemImage: "arrow.backward") { session.reorder(button.id, to: index - 1) }
                        .disabled(index == 0)
                    Button("Move Later", systemImage: "arrow.forward") { session.reorder(button.id, to: index + 1) }
                        .disabled(index == piece.buttons.count - 1)
                    Button("Take Out of Group", systemImage: "arrow.up.forward.square") {
                        session.takeOut(button.id)
                    }
                    Button("Remove from Layout", systemImage: "minus.circle", role: .destructive) {
                        session.remove(id: button.id)
                    }
                }
                .crestMenuActionLabelStyle()
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text("More for \(Text(button.part.title))"))
        }
    }
}
