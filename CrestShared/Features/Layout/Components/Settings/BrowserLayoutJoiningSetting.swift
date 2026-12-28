import SwiftUI

/// The actions no button of the layout runs yet, by section, any of which
/// joins the buttons of the piece picked in its editor.
struct BrowserLayoutJoiningSetting: View {
    // MARK: - Variables

    let setting: LayoutPieceSetting
    let piece: LayoutPiece
    let session: any BrowserLayoutEditing

    // MARK: - Actions - Presentation

    var body: some View {
        let sections = session.actions(matching: "").compactMap { section in
            let free = section.actions.filter { $0.placedID == nil }.map { BrowserLayoutPart($0.command) }
            return free.isEmpty ? nil : (section: section.section, parts: free)
        }
        return VStack(alignment: .leading, spacing: CrestSpacing.extraSmall) {
            Menu {
                ForEach(sections, id: \.section) { section in
                    Menu(String(localized: section.section.title), systemImage: section.section.symbol) {
                        ForEach(section.parts, id: \.self) { part in
                            Button(String(localized: part.title), systemImage: part.symbol) {
                                guard let command = part.command else { return }
                                session.join(command, with: piece)
                            }
                        }
                        .crestMenuActionLabelStyle()
                    }
                }
                .crestMenuActionLabelStyle()
            } label: {
                Label {
                    Text(setting.title)
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(sections.isEmpty)
            if let note = setting.note {
                Text(note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
