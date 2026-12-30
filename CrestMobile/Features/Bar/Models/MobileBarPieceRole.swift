/// A member of the core's `BarPieceView`, as the bar tells them apart: each a
/// case, reached through the core's visitor, so a piece the core adds fails to
/// compile until the bar draws it.
enum MobileBarPieceRole {
    case address
    case historyStep
    case tabs
    case spaces
    case site
    case reload
    case newTab
    case share
    case library
    case privateBrowsing
    case command

    // MARK: - Types

    private struct Visitor: BarPieceViewVisitor {
        func address() -> MobileBarPieceRole { .address }
        func historyStep() -> MobileBarPieceRole { .historyStep }
        func tabs() -> MobileBarPieceRole { .tabs }
        func spaces() -> MobileBarPieceRole { .spaces }
        func site() -> MobileBarPieceRole { .site }
        func reload() -> MobileBarPieceRole { .reload }
        func newTab() -> MobileBarPieceRole { .newTab }
        func share() -> MobileBarPieceRole { .share }
        func library() -> MobileBarPieceRole { .library }
        func `private`() -> MobileBarPieceRole { .privateBrowsing }
        func command() -> MobileBarPieceRole { .command }
    }

    // MARK: - Initializers

    @MainActor init(_ view: BarPieceView) {
        self = view.visit(with: Visitor())
    }
}
