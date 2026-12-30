import SwiftUI

/// A button that opens a menu the core lays out for one Space. It asks the
/// core for the rows as it opens, draws them and hands the chosen one back. It
/// knows no row by name, so one view serves every such menu.
struct CoreMenu<Question: Query, Face: View>: View where Question.Answer == MenuAnswer {
    // MARK: - Variables

    let browser: BrowserStore
    /// The Space the menu was drawn for, so a row can never act on another.
    let assignment: BrowserSpaceRuntimeAssignment
    /// What the core leaves out or dims because this surface can't do it.
    let surface: SidebarMenuSurface
    /// Does what only the view with the menu can of what a row asks for.
    let follow: (PlatformAction) -> Void
    /// The menu to ask for, where the window stands as the context says.
    let question: (CommandContext) -> Question
    @ViewBuilder let face: () -> Face

    // MARK: - Actions - Presentation

    var body: some View {
        Menu {
            CoreMenuContent(
                browser: browser, assignment: assignment, surface: surface, follow: follow, question: question)
        } label: {
            face()
        }
    }
}

/// The rows of an open menu the core lays out for one Space, in a `Menu` or a
/// `contextMenu`. They are a view of their own so that the core is asked as the
/// menu opens, not whenever what it opens from is drawn.
struct CoreMenuContent<Question: Query>: View where Question.Answer == MenuAnswer {
    // MARK: - Variables

    let browser: BrowserStore
    /// The Space the menu was drawn for, so a row can never act on another.
    let assignment: BrowserSpaceRuntimeAssignment
    /// What the core leaves out or dims because this surface can't do it.
    var surface: SidebarMenuSurface?
    /// Does what only the view with the menu can of what a row asks for.
    var follow: (PlatformAction) -> Void = { _ in }
    let question: (CommandContext) -> Question

    @Environment(\.browserCommandRunner) private var commands

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuRows(rows: rows, space: destination, choose: choose)
    }

    // MARK: - Actions - Reading

    /// The core's answer is a value, so the menu observes the session it was
    /// made from.
    private var rows: [MenuRow] {
        guard var context = commands?.context else { return [] }
        _ = browser.sessionRevision
        context.spaceID = assignment.spaceID
        return (try? browser.core.query(question(context)).rows) ?? []
    }

    private func destination(of choice: MenuChoice) -> BrowserSpaceIdentity? {
        choice.destinationSpaceID.flatMap { browser.spaceModel($0)?.identity }
    }

    // MARK: - Actions - Choosing

    /// Runs a command as its keys do, and any other row through the core. What
    /// a row leaves to the platform the window's performer does, or `follow`.
    private func choose(_ choice: MenuChoice) {
        guard browser.spaceModel(matching: assignment) != nil else { return }
        if case .menuCommandChoice(let row) = choice {
            commands?.perform(row.command, inSpace: assignment.spaceID)
        } else {
            let direction = commands?.context.layoutDirection ?? .leftToRight
            browser.choose(choice, matching: assignment, direction: direction, surface: surface).forEach(follow)
        }
    }
}
