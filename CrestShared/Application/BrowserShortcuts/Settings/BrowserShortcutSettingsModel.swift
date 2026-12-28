import Foundation
import Observation

/// The shortcut settings: what a person looks for, the row that waits for
/// keys, and the row that asks before it takes them from another. The core
/// searches, decides and keeps the choices.
@Observable
@MainActor
final class BrowserShortcutSettingsModel {
    // MARK: - Types

    /// What the rows were last looked up for.
    private struct Search: Equatable {
        let text: String
        let filter: ShortcutFilter
        let offered: [BrowserCommand]
    }

    // MARK: - Variables

    private let shortcuts: BrowserShortcutStore

    var searchText = "" {
        didSet { if searchText != oldValue { stopAsking() } }
    }
    var filter = ShortcutFilter.everything {
        didSet {
            guard filter != oldValue else { return }
            keySearch = nil
            stopAsking()
        }
    }

    /// The search for whoever holds a combination, or nil while the person
    /// searches by words.
    private(set) var keySearch: BrowserShortcutKeySearch?
    private(set) var recording: BrowserShortcutRecording?
    private(set) var question: BrowserShortcutQuestion?
    /// What the page last had to say aloud, which the view that shows it says.
    private(set) var announcement: BrowserShortcutAnnouncement?

    /// What the search found. It stays until the person looks for something
    /// else or leaves the page, so a row whose keys they change does not leave
    /// from under them.
    @ObservationIgnored private var found: (search: Search, matches: ShortcutMatches)?

    var hasCustomizations: Bool { shortcuts.hasCustomizations }

    /// The rows the search found, in cards by section, the system's keys last.
    var groups: [BrowserShortcutGroup] {
        let matches = matches
        var rows: [CommandSection: [BrowserShortcutRow]] = [:]
        var shownTargets: Set<NumberedSelectionTarget> = []
        for match in matches.matches {
            if let target = match.command.selects, let numbers = shortcuts.numberedShortcuts(for: target) {
                guard shownTargets.insert(target).inserted else { continue }
                rows[match.command.section, default: []].append(
                    BrowserShortcutRow(numbers, symbol: match.command.symbol, foundBy: match.foundBy))
            } else if let binding = shortcuts.binding(for: match.command) {
                rows[match.command.section, default: []].append(BrowserShortcutRow(binding, foundBy: match.foundBy))
            }
        }
        var groups = CommandSection.all.compactMap { section in
            rows[section].map { BrowserShortcutGroup(id: section.name, title: section.title, rows: $0) }
        }
        let fixed = shortcuts.fixedShortcuts.filter { matches.fixed.contains($0.shortcut) }.map(BrowserShortcutRow.init)
        if !fixed.isEmpty {
            let filter = ShortcutFilter.setBySystem
            groups.append(BrowserShortcutGroup(id: filter.name, title: filter.title, rows: fixed))
        }
        return groups
    }

    private var matches: ShortcutMatches {
        if let holders = keySearch?.holders {
            return ShortcutMatches(
                matches: holders.commands.map { CommandMatch(command: $0, foundBy: nil) },
                fixed: holders.fixed.map { [$0] } ?? [])
        }
        let search = Search(
            text: keySearch == nil ? searchText : "", filter: filter, offered: shortcuts.bindings.map(\.command))
        if let found, found.search == search { return found.matches }
        let matches = shortcuts.shortcuts(matching: search.text, in: search.filter)
        found = (search, matches)
        return matches
    }

    // MARK: - Initializers

    init(shortcuts: BrowserShortcutStore) {
        self.shortcuts = shortcuts
    }

    // MARK: - Actions - Searching

    /// Leaves nothing waiting on a page that is no longer shown, and has what
    /// it lists right for when it shows once more.
    func disappear() {
        stopAsking()
        endKeySearch()
        lookAgain()
    }

    /// Waits for a combination to look for, or goes back to searching by words.
    func toggleKeySearch() {
        stopAsking()
        guard keySearch == nil else {
            keySearch = nil
            return
        }
        filter = .everything
        keySearch = BrowserShortcutKeySearch()
    }

    /// Finds who holds `shortcut`.
    func search(for shortcut: BrowserShortcut) {
        let holders = shortcuts.holders(of: shortcut)
        keySearch?.shortcut = shortcut
        keySearch?.holders = holders
        let titles = groups.flatMap(\.rows).map { String(localized: $0.title) }
        let answer = titles.isEmpty ? [String(localized: SettingsLabel.noActionUsesKeys.text)] : titles
        announce([holders.caps.spokenDescription()] + answer)
    }

    /// Waits again for a combination to look for in place of the one found.
    func resumeKeySearch() {
        guard keySearch != nil else { return }
        stopAsking()
        keySearch?.isWaiting = true
    }

    /// Ends the wait for a combination, keeping the one already found.
    func endKeySearch() {
        if keySearch?.holders == nil { keySearch = nil }
        keySearch?.isWaiting = false
    }

    /// Looks up again what the person looks for, so a row that no longer
    /// answers to it leaves.
    private func lookAgain() {
        found = nil
        if let shortcut = keySearch?.shortcut { keySearch?.holders = shortcuts.holders(of: shortcut) }
    }

    // MARK: - Actions - Recording

    /// Waits for keys for `row`, or stops waiting for them.
    func toggleRecording(_ row: BrowserShortcutRow) {
        guard let subject = row.subject else { return }
        if recording?.rowID == row.id {
            recording = nil
        } else {
            beginRecording(subject, in: row.id)
        }
    }

    /// Waits for keys for `subject`, a row's own or one number of it, in the
    /// row `id`.
    func beginRecording(_ subject: any BrowserShortcutSubject, in id: BrowserShortcutRow.ID) {
        endKeySearch()
        question = nil
        recording = BrowserShortcutRecording(rowID: id, subject: subject)
    }

    func endRecording(in id: BrowserShortcutRow.ID) {
        if recording?.rowID == id { recording = nil }
    }

    /// Gives what waits the keys that were pressed, or says why it can't have
    /// them: nil stands for keys that could not be read.
    func record(_ shortcut: BrowserShortcut?) {
        guard let recording else { return }
        self.recording = nil
        guard let shortcut, shortcut.isValid else {
            let request = BrowserShortcutRequest(
                rowID: recording.rowID, subject: recording.subject, shortcut: shortcut)
            return ask(BrowserShortcutInvalid().question(about: request, caps: []))
        }
        send(BrowserShortcutRequest(rowID: recording.rowID, subject: recording.subject, shortcut: shortcut))
    }

    /// Leaves what waits without keys.
    func clearRecorded() {
        guard let recording else { return }
        self.recording = nil
        recording.subject.clear(in: shortcuts)
    }

    // MARK: - Actions - Changes

    func clear(_ row: BrowserShortcutRow) {
        stopAsking()
        row.subject?.clear(in: shortcuts)
    }

    func reset(_ row: BrowserShortcutRow) {
        guard let subject = row.subject else { return }
        stopAsking()
        send(BrowserShortcutRequest(rowID: row.id, subject: subject, shortcut: nil), caps: row.defaultCaps)
    }

    func resetAll() {
        stopAsking()
        shortcuts.resetAll()
        lookAgain()
    }

    /// Asks the core for `request`, whose row then asks what the core left to
    /// the person. `caps` are its keys as they are written, where the row
    /// already knows them.
    func send(_ request: BrowserShortcutRequest, takingKeys takesKeys: Bool = false, caps: [KeyCap]? = nil) {
        let result = request.send(to: shortcuts, takingKeys: takesKeys)
        let pressed = request.shortcut.map { shortcuts.holders(of: $0).caps }
        ask(result.question(about: request, caps: caps ?? pressed ?? []))
    }

    // MARK: - Actions - Questions

    func answerQuestion() {
        guard let question else { return }
        self.question = nil
        question.answer.give(self, question.request)
    }

    func cancelQuestion() {
        question = nil
    }

    private func ask(_ question: BrowserShortcutQuestion?) {
        self.question = question
        guard let question else { return }
        announce([question.caps.spokenDescription(), question.message])
    }

    private func announce(_ parts: [String]) {
        announcement = BrowserShortcutAnnouncement(text: parts.filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func stopAsking() {
        recording = nil
        question = nil
    }

    // MARK: - Actions - Options

    func options(for row: BrowserShortcutRow) -> BrowserShortcutRowOptions? {
        guard let bindings = bindings(of: row), let first = bindings.first else { return nil }
        return BrowserShortcutRowOptions(
            repeatsWhileHeld: bindings.allSatisfy(\.repeatsWhileHeld),
            choosesPreference: bindings.contains(where: \.choosesPreference),
            preference: bindings.allSatisfy { $0.preference == first.preference } ? first.preference : nil,
            numbers: bindings.count > 1 ? bindings : [])
    }

    func choose(_ preference: ShortcutPreference, for row: BrowserShortcutRow) {
        for binding in bindings(of: row) ?? [] where binding.choosesPreference {
            shortcuts.choose(preference, for: binding.command)
        }
    }

    func choose(repeatsWhileHeld repeats: Bool, for row: BrowserShortcutRow) {
        for binding in bindings(of: row) ?? [] {
            shortcuts.choose(repeatsWhileHeld: repeats, for: binding.command)
        }
    }

    private func bindings(of row: BrowserShortcutRow) -> [ShortcutBinding]? {
        row.subject?.commands(in: shortcuts).compactMap(shortcuts.binding(for:))
    }
}

/// What the page says aloud as it answers: a new one each time, so the same
/// words are said again.
struct BrowserShortcutAnnouncement: Identifiable, Equatable, Sendable {
    let id = UUID()
    let text: String
}

/// A search by pressing keys: who holds those last pressed, and whether the
/// next ones are looked for in their place.
struct BrowserShortcutKeySearch: Equatable, Sendable {
    var isWaiting = true
    var shortcut: BrowserShortcut?
    var holders: ShortcutHolders?
}
