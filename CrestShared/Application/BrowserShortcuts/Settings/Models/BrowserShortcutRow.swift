import Foundation

/// One row of the shortcut settings, as it stands now: a command, every number
/// of a target, or keys the system keeps.
struct BrowserShortcutRow: Identifiable, Equatable, Sendable {
    // MARK: - Variables

    let id: String
    let symbol: String
    let title: LocalizedStringResource
    let caps: [KeyCap]
    let defaultCaps: [KeyCap]
    /// The other keys that do the same while the row has its default ones.
    let alternates: [[KeyCap]]
    /// The numbers have keys that are not one combination with each digit.
    let differs: Bool
    let isCustomized: Bool
    /// The word a search found the row by, where its title does not show why.
    let foundBy: String?
    /// The command the person gave the system's keys to, for a row that lost
    /// them.
    let takenBy: BrowserCommand?
    /// Whether no command may have the row's keys either.
    let isLocked: Bool
    /// What the row gives keys to, or nil for keys of the system's own.
    let subject: (any BrowserShortcutSubject)?

    /// Whether the row says which keys it had: they are not the ones it has.
    var showsDefault: Bool { isCustomized && (differs || caps != defaultCaps) }

    // MARK: - Initializers

    init(_ binding: ShortcutBinding, foundBy: String?) {
        id = binding.command.name
        symbol = binding.command.symbol
        title = binding.command.title
        caps = binding.caps
        defaultCaps = binding.defaultCaps
        alternates = binding.alternates.map(\.caps)
        differs = false
        isCustomized = binding.isCustomized
        self.foundBy = foundBy
        takenBy = nil
        isLocked = false
        subject = binding.command
    }

    init(_ numbers: NumberedShortcuts, symbol: String, foundBy: String?) {
        id = numbers.target.name
        self.symbol = symbol
        title = numbers.target.title
        caps = numbers.caps
        defaultCaps = numbers.defaultCaps
        alternates = []
        differs = numbers.differs
        isCustomized = numbers.isCustomized
        self.foundBy = foundBy
        takenBy = nil
        isLocked = false
        subject = numbers.target
    }

    init(_ fixed: FixedShortcutBinding) {
        id = fixed.shortcut.name
        symbol = fixed.shortcut.symbol
        title = fixed.shortcut.title
        caps = fixed.caps
        defaultCaps = fixed.caps
        alternates = []
        differs = false
        isCustomized = false
        foundBy = nil
        takenBy = fixed.takenBy
        isLocked = !fixed.shortcut.givesWay
        subject = nil
    }

    // MARK: - Actions - Identity

    /// The subject is the one the identifier names.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.caps == rhs.caps && lhs.defaultCaps == rhs.defaultCaps
            && lhs.alternates == rhs.alternates && lhs.differs == rhs.differs && lhs.isCustomized == rhs.isCustomized
            && lhs.foundBy == rhs.foundBy && lhs.takenBy == rhs.takenBy
    }
}

/// A card of the shortcut settings: the rows of one section of commands, or
/// the keys the system keeps.
struct BrowserShortcutGroup: Identifiable, Sendable {
    let id: String
    let title: LocalizedStringResource
    let rows: [BrowserShortcutRow]
}

/// A row waiting for keys, and what they are for: its own subject, or one
/// number of it.
struct BrowserShortcutRecording: Sendable {
    let rowID: BrowserShortcutRow.ID
    let subject: any BrowserShortcutSubject
}

/// What a row's menu shows of its commands besides their keys.
struct BrowserShortcutRowOptions {
    /// Whether holding the keys repeats every one of them.
    let repeatsWhileHeld: Bool
    /// Whether a person may choose who answers the keys on a page that uses
    /// them too.
    let choosesPreference: Bool
    /// Who answers them there, or nil where the numbers of a row disagree.
    let preference: ShortcutPreference?
    /// Each number of a row that stands for several, with its own keys.
    let numbers: [ShortcutBinding]
}
