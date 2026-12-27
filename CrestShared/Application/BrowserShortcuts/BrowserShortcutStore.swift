import Foundation

/// The platform's side of the core's shortcut bindings.
///
/// The core owns the catalog, the person's choices, conflicts, which commands
/// this device offers, and what the numbered commands reach; the device store
/// keeps the choices. This store reads each offered command's live chord from
/// the read model and sends the person's changes as intents.
@MainActor
final class BrowserShortcutStore {
    // MARK: - Static Variables

    private static let log = DiagnosticLog.shortcuts

    // MARK: - Variables

    private let core: CrestCore

    /// Whether the person changed any shortcut, including one this device does
    /// not offer.
    var hasCustomizations: Bool {
        core.state.shortcutsAreCustomized
    }

    /// Every command this device offers, with its keys and how they behave.
    var bindings: [ShortcutBinding] { core.state.shortcutBindings }

    /// The keys this device keeps for something of its own.
    var fixedShortcuts: [FixedShortcutBinding] { core.state.fixedShortcuts }

    // MARK: - Initializers

    /// A store over `core`. It carries the choices an installed release kept
    /// under `crest.keyboard-shortcuts.v1`, `legacyOverrides`, into the core's
    /// device store once, and reads every offered command's chord.
    init(core: CrestCore, legacyOverrides: Data? = nil) {
        self.core = core
        do {
            try core.send(AdoptShortcuts(overrides: legacyOverrides))
        } catch {
            Self.log.error(
                "The core could not adopt the saved shortcuts: \(DiagnosticLog.describe(error))")
        }
    }

    /// A store over a memory-only core of its own, as previews and tests
    /// use, which keeps nothing.
    convenience init() {
        self.init(core: CrestCore())
    }

    // MARK: - Actions - Adoption

    /// Names, once, the shortcuts an earlier release saved with the symbol
    /// Shift types on a digit key by that digit, reading `digits` from the
    /// keyboard layout in use.
    func adoptShiftedDigits(_ digits: [ShiftedDigit]) {
        do {
            try core.send(AdoptShiftedDigitShortcuts(digits: digits))
        } catch {
            Self.log.error(
                "The core could not rename the saved shifted digits: \(DiagnosticLog.describe(error))")
        }
    }

    // MARK: - Actions - Reading direction

    /// Tells the core which way the interface reads, which says what stands
    /// where ← and → point.
    func report(_ direction: InterfaceLayoutDirection) {
        do {
            try core.send(ReportLayoutDirection(direction: direction))
        } catch {
            Self.log.error(
                "The core could not note the reading direction: \(DiagnosticLog.describe(error))")
        }
    }

    // MARK: - Actions - Bindings

    func shortcut(for command: BrowserCommand) -> BrowserShortcut? {
        core.state.shortcuts[command]?.keys.flatMap(BrowserShortcut.init(boundKeys:))
    }

    /// `command`'s keys now, as the platform writes them: none while it has
    /// none.
    func keyCaps(for command: BrowserCommand) -> [KeyCap] {
        core.state.shortcuts[command]?.caps ?? []
    }

    /// The keys the platform keeps for `fixed`, as it writes them: none where
    /// it keeps none, or once the person gave them to a command.
    func keyCaps(for fixed: FixedShortcut) -> [KeyCap] {
        guard let shortcut = fixed.shortcut, commands(assignedTo: shortcut).isEmpty else { return [] }
        return holders(of: shortcut).caps
    }

    func binding(for command: BrowserCommand) -> ShortcutBinding? {
        core.state.shortcuts[command]
    }

    /// The keys of every number of `target` as one, or nil where this device
    /// offers none of them.
    func numberedShortcuts(for target: NumberedSelectionTarget) -> NumberedShortcuts? {
        core.state.numberedShortcuts.first { $0.target == target }
    }

    /// Who answers `command`'s keys while a focused page uses them too.
    func preference(for command: BrowserCommand) -> ShortcutPreference {
        core.state.shortcuts[command]?.preference ?? command.defaultPreference
    }

    /// Whether `command` is bound to keys a focused text field edits with, so
    /// it takes them only when the field has nothing to do with them.
    func yieldsToTextEditing(_ command: BrowserCommand) -> Bool {
        core.state.shortcuts[command]?.yieldsToTextEditing == true
    }

    /// What `search` finds among what `filter` lists, by names or by keys, as
    /// the core searches them, in the order the settings list them.
    func shortcuts(matching search: String, in filter: ShortcutFilter) -> ShortcutMatches {
        (try? core.query(FindShortcuts(text: search, filter: filter))) ?? ShortcutMatches(matches: [], fixed: [])
    }

    /// Who answers to `shortcut` now, and how its keys are written.
    func holders(of shortcut: BrowserShortcut) -> ShortcutHolders {
        (try? core.query(FindShortcutHolders(keys: shortcut.keys)))
            ?? ShortcutHolders(caps: [], commands: [], fixed: nil)
    }

    /// Whether holding `command`'s keys keeps running it.
    func repeatsWhileHeld(_ command: BrowserCommand) -> Bool {
        core.state.shortcuts[command]?.repeatsWhileHeld ?? command.repeatsWhileHeld
    }

    /// The other chords `command` answers to while it holds its default one.
    func alternates(for command: BrowserCommand) -> [BrowserShortcut] {
        core.state.shortcuts[command]?.alternates.compactMap { BrowserShortcut(boundKeys: $0.keys) } ?? []
    }

    /// The commands `shortcut` is a second chord of.
    func commands(alsoAnsweringTo shortcut: BrowserShortcut) -> [BrowserCommand] {
        let keys = shortcut.keys
        return core.state.shortcutBindings.filter { binding in binding.alternates.contains { $0.keys == keys } }
            .map(\.command)
    }

    func commands(assignedTo shortcut: BrowserShortcut) -> [BrowserCommand] {
        let keys = shortcut.keys
        return core.state.shortcutBindings.filter { $0.keys == keys }.map(\.command)
    }

    // MARK: - Actions - Changes

    /// Binds `shortcut` to `command` unless another command holds it.
    func assign(_ shortcut: BrowserShortcut, to command: BrowserCommand) -> any BrowserShortcutAssignmentResult {
        answer(AssignShortcut(command: command, keys: shortcut.keys))
    }

    /// Binds `shortcut` to `command`, taking it from every command that holds it.
    func reassign(_ shortcut: BrowserShortcut, to command: BrowserCommand) -> any BrowserShortcutAssignmentResult {
        answer(ReassignShortcut(command: command, keys: shortcut.keys))
    }

    /// Makes `preference` answer `command`'s keys while a focused page uses
    /// them too.
    func choose(_ preference: ShortcutPreference, for command: BrowserCommand) {
        _ = answer(ChooseShortcutPreference(command: command, preference: preference))
    }

    /// Whether holding `command`'s keys keeps running it, from now on.
    func choose(repeatsWhileHeld repeats: Bool, for command: BrowserCommand) {
        _ = answer(ChooseShortcutRepeat(command: command, repeatsWhileHeld: repeats))
    }

    func clearShortcut(for command: BrowserCommand) {
        _ = answer(UnassignShortcut(command: command))
    }

    /// Puts `command` back on its defaults unless another command holds its
    /// default keys.
    @discardableResult
    func reset(_ command: BrowserCommand) -> any BrowserShortcutAssignmentResult {
        answer(ResetShortcut(command: command))
    }

    /// Puts `command` back on its defaults, taking its default keys from every
    /// command that holds them.
    func reclaim(_ command: BrowserCommand) -> any BrowserShortcutAssignmentResult {
        answer(ReclaimShortcut(command: command))
    }

    /// Holds every number of `target` with `modifiers`, taking those keys from
    /// the commands that hold them only when `takesKeys`.
    func assign(
        _ modifiers: ShortcutModifiers, toNumbersOf target: NumberedSelectionTarget, takingKeys takesKeys: Bool
    ) -> any BrowserShortcutAssignmentResult {
        answer(AssignNumberedShortcuts(target: target, modifiers: modifiers, takesKeys: takesKeys))
    }

    func clearNumbers(of target: NumberedSelectionTarget) {
        _ = answer(UnassignNumberedShortcuts(target: target))
    }

    /// Puts every number of `target` back on its defaults, taking those keys
    /// from the commands that hold them only when `takesKeys`.
    func resetNumbers(
        of target: NumberedSelectionTarget, takingKeys takesKeys: Bool
    ) -> any BrowserShortcutAssignmentResult {
        answer(ResetNumberedShortcuts(target: target, takesKeys: takesKeys))
    }

    func resetAll() {
        _ = answer(ResetShortcuts())
    }

    private func answer(_ intent: some ShortcutIntent) -> any BrowserShortcutAssignmentResult {
        do {
            try core.send(intent)
            return BrowserShortcutAssigned()
        } catch .shortcutInUse(let refusal) {
            return BrowserShortcutInUse(commands: refusal.commands, fixed: refusal.fixed)
        } catch .shortcutIsFixed(let refusal) {
            return BrowserShortcutReserved(shortcut: refusal.shortcut)
        } catch .invalidShortcut {
            return BrowserShortcutInvalid()
        } catch {
            Self.log.error(
                "The core refused \(String(describing: type(of: intent))): \(DiagnosticLog.describe(error))"
            )
            return BrowserShortcutInvalid()
        }
    }
}
