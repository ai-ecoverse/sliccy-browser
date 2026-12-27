import Synchronization

/// The answers the core gave to one kind of question it answers from the
/// question alone, kept by question, so a view that draws the same thing again
/// never asks again. Views on any thread may read it. It forgets every answer
/// once it holds `capacity` of them, which a drag through many colors reaches.
final class CoreAnswerTable<Question: Query & Hashable & Sendable>: Sendable where Question.Answer: Sendable {
    // MARK: - Variables

    private let capacity: Int
    private let answers = Mutex<[Question: Question.Answer]>([:])

    // MARK: - Initializers

    init(capacity: Int) {
        self.capacity = capacity
    }

    // MARK: - Actions - Reading

    /// The core's answer to `question`, asked only the first time. The core
    /// must be able to answer it, so a refusal is a build bug.
    func answer(to question: Question) -> Question.Answer {
        if let known = answers.withLock({ $0[question] }) { return known }
        let answer: Question.Answer
        do {
            answer = try CrestCore.answer(question)
        } catch {
            preconditionFailure("The core must answer \(question): \(error)")
        }
        answers.withLock { answers in
            if answers.count >= capacity { answers.removeAll(keepingCapacity: true) }
            answers[question] = answer
        }
        return answer
    }
}
