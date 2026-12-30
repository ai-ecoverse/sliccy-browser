import Foundation

/// A page's question whether to send a form again, which WebKit's navigation
/// waits for. It is answered once: by the person, or withdrawn when another
/// navigation replaces the one that asked or the page closes.
@MainActor
final class WebKitFormResubmission {
    // MARK: - Types

    enum Answer {
        /// The person chose to send the form again.
        case send
        /// The person kept the page as it is.
        case stay
        /// Nothing waits for the question any more.
        case withdrawn
    }

    private struct Waiting {
        let id: UUID
        let dismissal: BrowserPromptDismissal
        let answer: @MainActor (Answer) -> Void
    }

    // MARK: - Variables

    private var waiting: Waiting?
    /// Whether the person has yet to answer.
    var isAsking: Bool { waiting != nil }

    // MARK: - Actions - Asking

    /// Shows `prompt` on `host`, in place of a question that still waits.
    func ask(
        _ prompt: FormResubmissionPrompt, on host: any WebKitPageHosting, answer: @escaping @MainActor (Answer) -> Void
    ) {
        withdraw()
        let question = Waiting(id: UUID(), dismissal: BrowserPromptDismissal(), answer: answer)
        waiting = question
        host.ask(prompt, dismissal: question.dismissal) { [weak self] sends in
            self?.settle(question.id, with: sends ? .send : .stay)
        }
    }

    /// Closes the question that waits, if one does, and sends nothing.
    func withdraw() {
        guard let waiting else { return }
        settle(waiting.id, with: .withdrawn)
        waiting.dismissal.dismiss()
    }

    private func settle(_ id: UUID, with answer: Answer) {
        guard let question = waiting, question.id == id else { return }
        waiting = nil
        question.answer(answer)
    }
}
