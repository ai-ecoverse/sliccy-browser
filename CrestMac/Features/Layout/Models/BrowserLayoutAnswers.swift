/// The core's last answers to one kind of question a piece asks as it draws,
/// so one that draws again as it was asks nothing. Each piece keeps its own
/// few, as a resize or a swipe changes what it asks from frame to frame, where
/// a ``CoreAnswerTable`` every view shares would fill. Only for questions
/// whose answers follow from what they ask alone.
@MainActor
final class BrowserLayoutAnswers<Question: Query & Equatable> {
    // MARK: - Variables

    /// How many answers it keeps: as many as the piece asks for as it draws
    /// once, such as how far the pins of each Space in a swipe's view reach.
    private let capacity: Int
    /// The answers, the latest last.
    private var kept: [(question: Question, answer: Question.Answer)] = []

    // MARK: - Initializers

    init(capacity: Int = 1) {
        self.capacity = capacity
    }

    // MARK: - Actions - Answering

    /// The answer to `question`: the one it kept, else the one the window
    /// already has, `known`, else `core`'s. Nil where the core refuses, which
    /// it doesn't keep.
    func answer(
        to question: Question, known: @autoclosure () -> Question.Answer? = nil, from core: CrestCore
    ) -> Question.Answer? {
        if let last = kept.last(where: { $0.question == question }) { return last.answer }
        guard let answer = known() ?? (try? core.query(question)) else { return nil }
        if kept.count == capacity { kept.removeFirst() }
        kept.append((question, answer))
        return answer
    }
}
