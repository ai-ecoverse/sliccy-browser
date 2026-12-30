import SwiftUI

/// The rows of a menu the core answered, for a `Menu` or a `contextMenu`: each
/// with its icon and the keys that do the same, submenus included. The core says what each row is and
/// whether it is enabled; choosing one hands its choice to `choose`.
struct CoreMenuRows: View {
    // MARK: - Variables

    let rows: [MenuRow]
    /// The Space a choice leads to, whose crest its row draws.
    let space: (MenuChoice) -> BrowserSpaceIdentity?
    let choose: (MenuChoice) -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        // Rows have no identity of their own: an answer is drawn whole, in the core's order.
        ForEach(Array(CoreMenuSection.sections(of: rows).enumerated()), id: \.offset) { _, section in
            if let title = section.title {
                Section(title) { controls(section.rows) }
            } else {
                controls(section.rows)
            }
        }
        .crestMenuActionLabelStyle()
    }

    private func controls(_ rows: [MenuRow]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            CoreMenuRowControl(row: row, space: space, choose: choose)
        }
    }
}

/// A run of a menu's rows: those under one heading, or those before the first.
/// A native menu puts its own divider on both sides of a section with a
/// heading, so the ones the core lays there are left out.
private struct CoreMenuSection {
    // MARK: - Variables

    var title: String?
    var rows: [MenuRow] = []

    // MARK: - Static Actions

    static func sections(of rows: [MenuRow]) -> [CoreMenuSection] {
        var sections = [CoreMenuSection()]
        for row in rows {
            switch row {
            case .menuSectionHeaderRow(let header):
                if case .menuSeparatorRow = sections[sections.count - 1].rows.last {
                    sections[sections.count - 1].rows.removeLast()
                }
                sections.append(CoreMenuSection(title: header.title))
            case .menuSeparatorRow where sections[sections.count - 1].title != nil:
                sections.append(CoreMenuSection())
            default:
                sections[sections.count - 1].rows.append(row)
            }
        }
        return sections.filter { $0.title != nil || !$0.rows.isEmpty }
    }
}

/// One row of a menu the core answered, as the control it is: a button, a menu
/// of its own or a switch, with its title and icon as a label. A bar that keeps
/// a row out of a menu draws it the same way, in the bar's own label style.
struct CoreMenuRowControl: View {
    // MARK: - Variables

    let row: MenuRow
    /// The Space a choice leads to, whose crest its row draws.
    let space: (MenuChoice) -> BrowserSpaceIdentity?
    let choose: (MenuChoice) -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        switch row {
        case .menuActionRow(let value): action(value)
        case .menuNoteRow(let value): note(value)
        case .menuSectionHeaderRow(let value): Section(value.title) {}
        case .menuSeparatorRow: Divider()
        case .menuSubmenuRow(let value): submenu(value)
        case .menuToggleRow(let value): toggle(value)
        }
    }

    // MARK: - Actions - Rows

    private func action(_ value: MenuActionRow) -> some View {
        Button(role: value.isDestructive ? .destructive : nil) {
            choose(value.choice)
        } label: {
            value.icon.drawn(by: CoreMenuLabel(title: value.title, space: space(value.choice)))
        }
        .menuKeys(value.keys)
        .disabled(!value.isEnabled)
    }

    private func note(_ value: MenuNoteRow) -> some View {
        Button {
        } label: {
            value.icon.drawn(by: CoreMenuLabel(title: value.title, space: nil))
        }
        .disabled(true)
    }

    private func submenu(_ value: MenuSubmenuRow) -> some View {
        Menu {
            CoreMenuRows(rows: value.items, space: space, choose: choose)
        } label: {
            value.icon.drawn(by: CoreMenuLabel(title: value.title, space: nil))
        }
        .tint(.primary)
        .disabled(!value.isEnabled)
    }

    private func toggle(_ value: MenuToggleRow) -> some View {
        Toggle(isOn: Binding(get: { value.isChecked }, set: { _ in choose(value.choice) })) {
            value.icon.drawn(by: CoreMenuLabel(title: value.title, space: space(value.choice)))
        }
        .menuKeys(value.keys)
        .disabled(!value.isEnabled)
    }
}
