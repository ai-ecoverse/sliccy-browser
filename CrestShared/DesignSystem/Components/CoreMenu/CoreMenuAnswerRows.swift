import SwiftUI

/// The rows of an open menu the core lays out for something other than a
/// window's Space, such as the site of a page. They are a view of their own so
/// that the core is asked as the menu opens, not whenever what it opens from is
/// drawn.
struct CoreMenuAnswerRows<Question: Query>: View where Question.Answer == MenuAnswer {
    // MARK: - Variables

    let core: CrestCore
    /// The menu to ask for, or nil while there is nothing to ask about.
    let question: Question?
    /// The Space a choice leads to, whose crest its row draws.
    var space: (MenuChoice) -> BrowserSpaceIdentity? = { _ in nil }
    let choose: (MenuChoice) -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuRows(rows: question.flatMap { try? core.query($0).rows } ?? [], space: space, choose: choose)
    }
}

extension CrestCore {
    // MARK: - Actions - Choosing

    /// Runs the row `choice` of a menu in the window `windowID`, or outside
    /// any. A row whose subject is gone by now does nothing.
    func choose(_ choice: MenuChoice, in windowID: UUID? = nil) {
        choose(choice, in: CommandContext(windowID: windowID, layoutDirection: .leftToRight, fromKeys: false))
    }

    /// Runs the row `choice` of a menu opened where `context` says.
    func choose(_ choice: MenuChoice, in context: CommandContext) {
        _ = try? send(ChooseMenuEntry(choice: choice, context: context, surface: nil))
    }
}
