import Foundation

/// Shows the questions waiting on the person, one at a time in each window, in
/// the order the core lists them (`WaitingQuestions`). The core decides which
/// questions wait, their order, their words, their buttons and the keys that
/// press them; this finds the window of each and hands it to the platform's
/// sheet. What Crest asks itself, such as whether to send a form again, takes
/// its turn after them. A question that no longer waits closes, and the next
/// one shows.
@MainActor
final class BrowserQuestionLine {
    // MARK: - Types

    /// A question Crest asks itself, or a sign-in its page asks for the core.
    private struct Own {
        let id: UUID
        let question: BrowserQuestion
        weak var place: (any BrowserQuestionPlace)?
        /// Hears that the question closed unanswered.
        let withdrawn: @MainActor () -> Void
    }

    private struct Place {
        weak var value: (any BrowserQuestionPlace)?
    }

    /// One question that may show now, and where.
    private struct Ready {
        let id: UUID
        let question: BrowserQuestion
        let place: (any BrowserQuestionPlace)?
    }

    /// A question on screen, or closing.
    private struct Shown {
        weak var window: BrowserPlatformWindow?
        let sheet: BrowserPlatformQuestionSheet
        var isClosing = false
    }

    // MARK: - Variables

    private weak var core: CrestCore?
    /// The page that shows each question it was asked.
    private var pages: [UUID: Place] = [:]
    /// What shows the questions of each of the core's windows.
    private var windows: [UUID: Place] = [:]
    private var own: [Own] = []
    private var shown: [UUID: Shown] = [:]
    /// The questions answered here that the core may still list.
    private var answered: Set<UUID> = []

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
        core.follow(WaitingQuestions(), owner: self) { [weak self] in self?.refresh() }
    }

    // MARK: - Actions - Places

    /// The questions of the core's window `windowID` show where `place` is.
    func show(questionsOf windowID: UUID, in place: any BrowserQuestionPlace) {
        windows[windowID] = Place(value: place)
    }

    /// The core's question `promptID` shows where `page` is.
    func show(_ promptID: UUID, on page: any BrowserQuestionPlace) {
        pages[promptID] = Place(value: page)
        refresh()
    }

    // MARK: - Actions - Asking

    /// Asks `question` where `place` is, in the turn of the core's question
    /// `promptID` when it answers one. It closes with `dismissal`, and
    /// `withdrawn` hears when it closes unanswered.
    func ask(
        _ question: BrowserQuestion, for promptID: UUID = UUID(), on place: (any BrowserQuestionPlace)?,
        dismissal: BrowserPromptDismissal? = nil, withdrawn: @escaping @MainActor () -> Void = {}
    ) {
        own.append(Own(id: promptID, question: question, place: place, withdrawn: withdrawn))
        dismissal?.attach { [weak self] in self?.withdraw(promptID) }
        refresh()
    }

    /// Asks `question`, which the core says belongs to its window `windowID`.
    func ask(
        _ question: BrowserQuestion, in windowID: UUID?, dismissal: BrowserPromptDismissal,
        withdrawn: @escaping @MainActor () -> Void
    ) {
        ask(question, on: windowID.flatMap { windows[$0]?.value }, dismissal: dismissal, withdrawn: withdrawn)
    }

    private func withdraw(_ id: UUID) {
        guard let index = own.firstIndex(where: { $0.id == id }) else { return }
        let question = own.remove(at: index)
        refresh()
        question.withdrawn()
    }

    // MARK: - Actions - Showing

    /// Closes what no longer waits, then shows the first question of each
    /// window that shows none. It reads the list again after each, since an
    /// app without a window waits for its question's answer while it shows.
    private func refresh() {
        let waiting = Set(ready().map(\.id))
        for (id, question) in shown where !question.isClosing && !waiting.contains(id) {
            shown[id]?.isClosing = true
            question.sheet.close { [weak self] in
                self?.shown[id] = nil
                self?.refresh()
            }
        }
        while let next = ready().first(where: { shown[$0.id] == nil && isFree(window(of: $0)) }) { show(next) }
    }

    private func window(of question: Ready) -> BrowserPlatformWindow? {
        BrowserPlatformQuestionSheet.window(for: question.place)
    }

    private func isFree(_ window: BrowserPlatformWindow?) -> Bool {
        !shown.values.contains { $0.window === window }
    }

    private func show(_ next: Ready) {
        let window = window(of: next)
        let sheet = BrowserPlatformQuestionSheet(next.question) { [weak self] button, entry in
            self?.answer(next.id, with: button, entry)
        }
        shown[next.id] = Shown(window: window, sheet: sheet)
        sheet.show(in: window)
    }

    /// The person pressed `button`, or the question couldn't be shown and
    /// `button` declines it.
    private func answer(_ id: UUID, with button: BrowserQuestion.Button?, _ entry: BrowserQuestion.Entry) {
        guard shown.removeValue(forKey: id) != nil else { return }
        answered.insert(id)
        own.removeAll { $0.id == id }
        button?.press(entry)
        refresh()
    }

    /// Every question that can show now, the core's first, oldest first. A
    /// page's question waits until its page says where it is, and a sign-in
    /// until its page asks it.
    private func ready() -> [Ready] {
        let waiting = core.flatMap { try? $0.query(WaitingQuestions()) }?.questions ?? []
        let listed = Set(waiting.map(\.promptID))
        pages = pages.filter { listed.contains($0.key) }
        answered.formIntersection(listed)
        let asked = waiting.compactMap { question -> Ready? in
            guard !answered.contains(question.promptID) else { return nil }
            if let own = own.first(where: { $0.id == question.promptID }) {
                return Ready(id: own.id, question: own.question, place: own.place)
            }
            let page = pages[question.promptID]?.value
            guard question.pageID == nil || page != nil, let drawn = BrowserQuestion(question, send: send) else {
                return nil
            }
            return Ready(
                id: question.promptID, question: drawn,
                place: page ?? question.windowID.flatMap { windows[$0]?.value })
        }
        return asked
            + own.filter { !listed.contains($0.id) }.map { Ready(id: $0.id, question: $0.question, place: $0.place) }
    }

    /// Sends the core an answer. One to a question that no longer waits
    /// changes nothing.
    private func send(_ intent: any Intent) {
        _ = try? core?.send(intent)
    }
}
