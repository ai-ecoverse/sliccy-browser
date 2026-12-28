import AppKit

/// A piece's menu in the layout editor: Grow, which fills its row or column,
/// where it may, Default Size, and Remove. Over a button of a group, the
/// button is taken out of the group or removed, before what the group offers.
/// Its other sizes are set in the editor's settings column and by its
/// grabbers.
@MainActor
final class BrowserLayoutEditorPieceMenu: NSMenu {
    // MARK: - Variables

    /// What each item does, by its tag.
    private var actions: [() -> Void] = []

    // MARK: - Initializers

    init(tile: BrowserLayoutEditorTile, session: BrowserLayoutEditorSession) {
        super.init(title: "")
        let placement = tile.placement
        let piece = placement.piece
        if tile.isMember {
            add(String(localized: "Take Out of Group"), symbol: "arrow.up.forward.square", isOn: false) {
                session.takeOut(tile.piece.id)
            }
            add(String(localized: "Remove from Layout"), symbol: "minus.circle", isOn: false) {
                session.remove(id: tile.piece.id)
            }
            addItem(.separator())
        }
        if let span = placement.span {
            if span.grows {
                let isAcross = placement.form.isAcross
                add(
                    String(localized: "Grow"),
                    symbol: isAcross ? "arrow.left.and.right" : "arrow.up.and.down", isOn: piece.grows
                ) { session.toggleGrowth(of: piece.id) }
            }
            if span.maximum > span.minimum || span.grows {
                add(
                    String(localized: "Default Size"), symbol: "arrow.counterclockwise", isOn: false,
                    isEnabled: session.canResetSize(piece)
                ) { session.resetSize(piece) }
            }
        }
        guard !piece.kind.isRequired else { return }
        if items.last?.isSeparatorItem == false { addItem(.separator()) }
        add(
            piece.isGroup ? String(localized: "Remove Group") : String(localized: "Remove"), symbol: "minus.circle",
            isOn: false
        ) { session.remove(piece) }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Actions - Items

    @objc private func choose(_ item: NSMenuItem) {
        guard actions.indices.contains(item.tag) else { return }
        actions[item.tag]()
    }

    // MARK: - Mutators

    private func add(
        _ title: String, symbol: String, isOn: Bool, isEnabled: Bool = true, action: @escaping () -> Void
    ) {
        let item = NSMenuItem(title: title, action: isEnabled ? #selector(choose(_:)) : nil, keyEquivalent: "")
        item.target = self
        item.tag = actions.count
        item.show(symbol: symbol)
        item.state = isOn ? .on : .off
        actions.append(action)
        addItem(item)
    }
}
