import SwiftUI

/// The rows of one of Site Controls' menus, which the core lays out for the
/// document they were opened on.
struct SiteControlsMenuRows<Question: Query>: View where Question.Answer == MenuAnswer {
    // MARK: - Variables

    let model: SiteControlsModel
    let question: (SiteControlTarget) -> Question?

    // MARK: - Actions - Presentation

    var body: some View {
        CoreMenuAnswerRows(
            core: model.core, question: model.prepared.flatMap { question($0.target) },
            space: { model.space(of: $0)?.identity }, choose: model.choose)
    }
}
