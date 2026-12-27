import SwiftUI

extension View {
    /// Says what this control does as the pointer rests on it: `command`'s
    /// title, or `title` where the control names itself otherwise, `reason` on
    /// a second line, such as why the control is off now, and the keys the
    /// person runs the command by, as they are now.
    ///
    /// `command` is nil while its keys would do something else than this
    /// control, such as Close Tab's on a tab the window doesn't show; the
    /// tooltip then has only the title.
    ///
    /// Apply it outside `disabled`, so a control that is off can say why. On
    /// the Mac it takes the place of `help`, so a control never wears both.
    /// Assistive technology hears the reason and the keys after the control's
    /// own label, which already says the title.
    ///
    /// Pass `fixed` in place of a command for a control whose keys the
    /// platform keeps.
    func commandHelp(
        _ command: BrowserCommand?, fixed: FixedShortcut? = nil, titled title: String? = nil, reason: String? = nil
    ) -> some View {
        modifier(CrestCommandHelp(command: command, fixed: fixed, title: title, reason: reason))
    }
}

/// What a tooltip says.
struct CrestTooltip: Equatable {
    // MARK: - Variables

    let title: String
    /// The line under the title, or nil for a tooltip of one line.
    let reason: String?
    let caps: [KeyCap]

    // MARK: - Actions - Accessibility

    /// What assistive technology hears after the control's own label.
    func spokenHint(locale: Locale) -> String {
        [reason ?? "", caps.spokenDescription(locale: locale)].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Names a command with the keys it has now, so no control can show keys of
/// its own.
private struct CrestCommandHelp: ViewModifier {
    // MARK: - Variables

    let command: BrowserCommand?
    let fixed: FixedShortcut?
    let title: String?
    let reason: String?

    @Environment(\.browserShortcuts) private var shortcuts
    @Environment(\.commandKeysActHere) private var keysActHere
    @Environment(\.locale) private var locale

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        let keyed = keysActHere ? command : nil
        content.modifier(
            CrestPlatformCommandTooltip(
                tooltip: CrestTooltip(
                    title: title ?? command?.title(locale: locale) ?? "", reason: reason,
                    caps: keyed.flatMap { shortcuts?.keyCaps(for: $0) } ?? fixedCaps),
                command: keyed))
    }

    private var fixedCaps: [KeyCap] {
        guard keysActHere, let fixed else { return [] }
        return shortcuts?.keyCaps(for: fixed) ?? []
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// The keys the person set for every command, which tooltips show; nil
    /// where nothing runs commands by keys.
    @Entry var browserShortcuts: BrowserShortcutStore?

    /// Whether the keys of a command, pressed now, act on what the controls
    /// here do. Not on a card of a Space or a page the window's commands leave
    /// alone, nor where no keyboard is attached; the controls there show no
    /// keys.
    @Entry var commandKeysActHere = true

    /// Whether Close Tab's keys, pressed now, close the tab the window shows,
    /// rather than a card in front of it or nothing. The iPhone and iPad set
    /// it; the Mac asks `BrowserWindowCommands` as the pointer rests.
    @Entry var closeTabKeysCloseShownTab = true
}
