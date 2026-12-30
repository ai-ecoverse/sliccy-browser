import Foundation

/// Moves a Space one place up or down the workspace's order, as the core
/// moves it: a primary with its whole group, and a Sub-Space among the
/// Sub-Spaces of its group.
@MainActor
struct BrowserSpaceOrderActions {
    let browser: BrowserStore
    let spaceID: UUID?

    var canMoveUp: Bool { canMove(.previous) }

    var canMoveDown: Bool { canMove(.next) }

    func moveUp() { move(.previous) }

    func moveDown() { move(.next) }

    /// Asked of the core again whenever the groups or their order change.
    private func canMove(_ direction: AdjacentDirection) -> Bool {
        guard let spaceID, browser.spaceModel(spaceID)?.group != nil else { return false }
        return browser.family.canSend(intent(spaceID, direction), from: browser)
    }

    private func move(_ direction: AdjacentDirection) {
        guard let spaceID else { return }
        browser.family.send(intent(spaceID, direction), from: browser)
    }

    private func intent(_ spaceID: UUID, _ direction: AdjacentDirection) -> MoveSpace {
        MoveSpace(workspaceID: browser.family.workspaceID, spaceID: spaceID, direction: direction)
    }
}
