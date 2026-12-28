/// What a piece of a wide window's layout draws as on touch: a member of the
/// core's `LayoutPieceRole`, or for a button the way its command draws, each
/// reached through the core's visitors, so one the core adds fails to compile
/// until a touch window draws it.
enum MobileLayoutPieceRole {
    case address
    case pins
    case tabs
    /// Every Space side by side, or one button for them.
    case spaces
    case spacesButton
    case nowPlaying
    case room
    case historyStep
    case reload
    case siteControls
    case library
    case newTab
    /// A button that only runs its command.
    case command
    /// One that another device draws and this one does not.
    case absent

    // MARK: - Types

    private struct RoleVisitor: LayoutPieceRoleVisitor {
        let piece: LayoutPiece

        func windowControls() -> MobileLayoutPieceRole { .absent }
        func command() -> MobileLayoutPieceRole { MobileLayoutPieceRole.button(piece.command) }
        func addressField() -> MobileLayoutPieceRole { .address }
        func pinnedTiles() -> MobileLayoutPieceRole { .pins }
        func pinnedCells() -> MobileLayoutPieceRole { .absent }
        func tabList() -> MobileLayoutPieceRole { .tabs }
        func spaceSwitcher() -> MobileLayoutPieceRole { .spaces }
        func spaceSelector() -> MobileLayoutPieceRole { .spacesButton }
        func widgetDeck() -> MobileLayoutPieceRole { .nowPlaying }
        func emptyRoom() -> MobileLayoutPieceRole { .room }
    }

    private struct ButtonVisitor: CommandButtonViewVisitor {
        let command: BrowserCommand

        func plain() -> MobileLayoutPieceRole { command == .newTab ? .newTab : .command }
        func historyStep() -> MobileLayoutPieceRole { .historyStep }
        func reload() -> MobileLayoutPieceRole { .reload }
        func siteControls() -> MobileLayoutPieceRole { .siteControls }
        func library() -> MobileLayoutPieceRole { .library }
        func downloads() -> MobileLayoutPieceRole { .command }
        func extensions() -> MobileLayoutPieceRole { .absent }
    }

    // MARK: - Initializers

    @MainActor init(_ piece: LayoutPiece) {
        self = piece.kind.role.visit(with: RoleVisitor(piece: piece))
    }

    // MARK: - Actions - Reading

    @MainActor private static func button(_ command: BrowserCommand?) -> MobileLayoutPieceRole {
        guard let command else { return .absent }
        let visitor = ButtonVisitor(command: command)
        return command.button?.view.visit(with: visitor) ?? visitor.plain()
    }
}
