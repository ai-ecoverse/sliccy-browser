import SwiftUI

/// The Spaces a Peek or Quick Window may go to, as the core lists them: every
/// unlocked one that stays. What holds the page takes it to the one chosen,
/// since the page is its own.
struct BrowserTransientSpaceMenuRows: View {
    // MARK: - Variables

    let browser: BrowserStore
    let select: (BrowserSpaceRuntimeAssignment) -> Void

    /// The core's answer is a value, so the menu observes the session it was
    /// made from.
    var rows: [MenuRow] {
        _ = browser.sessionRevision
        return (try? browser.core.query(PeekDestinationMenu(workspaceID: browser.family.workspaceID)).rows) ?? []
    }

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuRows(
            rows: rows, space: { space(of: $0)?.identity },
            choose: { choice in
                guard let space = space(of: choice) else { return }
                select(BrowserSpaceRuntimeAssignment(space: space))
            })
    }

    // MARK: - Actions - Reading

    private func space(of choice: MenuChoice) -> SpaceModel? {
        choice.destinationSpaceID.flatMap(browser.spaceModel)
    }
}
