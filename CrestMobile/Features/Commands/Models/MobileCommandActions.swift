import SwiftUI
import UIKit

/// The commands as they run in one window of an iPhone or iPad, or in the app
/// while no window has the keyboard. The keyboard's menus, the palette, Site
/// Controls and every button ask it the same way. The core says what each
/// command would do there and runs it; what it leaves to the app comes back to
/// the window's `MobileActionPerformer`. Nothing here is named for one
/// command.
@MainActor
struct MobileCommandActions {
    // MARK: - Variables

    let performer: MobileActionPerformer
    /// The window the commands run in; nil while the app has none in front,
    /// when only what needs no window runs.
    var content: MobileBrowserRootContent?
    /// The Space the commands act on where it isn't the one the window shows.
    var spaceID: UUID?
    /// The window's kept answers, which its views draw; nil where each
    /// question is asked anew, as a press asks it.
    var readings: CommandReadingsModel?

    private var browser: BrowserStore { performer.browser }

    // MARK: - Actions - Reading

    /// What `command` would do now, or nil where this device doesn't offer it.
    func reading(of command: BrowserCommand) -> CommandReading? {
        if let readings { return readings.reading(of: command) }
        // The core steps through the history it was last told of.
        content?.commandPage?.refreshNavigationState()
        return try? browser.core.query(CommandReadings(context: context, only: command)).first
    }

    /// Whether `command` runs now.
    func canPerform(_ command: BrowserCommand) -> Bool {
        reading(of: command)?.canPerform == true
    }

    /// Whether Close Tab, run now, closes the shown tab, with nothing in front
    /// of it to close first.
    var closesShownTab: Bool {
        canPerform(.closeTabOrWindow) && content?.standsInFront(.peek) != true
            && content?.standsInFront(.palette) != true
    }

    // MARK: - Actions - Performing

    /// Runs `command` when the window and its page allow it, or when the core's
    /// refusal is what the person should hear, putting an open palette away
    /// first unless the command opens or closes it itself. What opens for it,
    /// such as the share sheet, points at `origin`, where the button pressed
    /// lies in the window.
    func perform(_ command: BrowserCommand, from origin: CGRect? = nil) {
        let asked = askingAnew
        guard asked.reading(of: command)?.answersKeys == true else { return }
        guard let content else {
            browser.perform(command, in: asked.context)
            return
        }
        if !command.managesPalette { content.dismissCommandPalette() }
        let shown = content.shownPlace
        let context = asked.context
        let run = { _ = browser.perform(command, in: context) }
        let presentedItself = performer.answering(in: content, from: origin) {
            // A folder folds and unfolds where it stands.
            if command.section == .folders { CrestMotion.perform(.disclosure) { run() } } else { run() }
        }
        if !presentedItself { content.follow(command, from: shown) }
    }

    /// Runs `command` picked in the palette. The pick puts the palette away
    /// first, so the command acts on the window behind it, as Close Tab
    /// closes the tab rather than only the palette.
    func performFromPalette(_ command: BrowserCommand) -> Bool {
        guard askingAnew.reading(of: command)?.answersKeys == true else { return false }
        content?.dismissCommandPalette()
        perform(command)
        return true
    }

    /// The palette's commands and actions in this window, each with the keys
    /// the menus bind in `shortcuts`, or without any where it is nil, as with
    /// no keyboard attached.
    func paletteRegistry(shortcuts: BrowserShortcutStore?) -> BrowserCommandPaletteCommandRegistry {
        BrowserCommandPaletteCommandRegistry(
            keyCaps: { shortcuts?.keyCaps(for: $0) ?? [] },
            perform: performFromPalette,
            openSettings: {
                openSettings($0)
                return true
            },
            copy: { UIPasteboard.general.string = $0 }
        )
    }

    private var askingAnew: MobileCommandActions {
        var asked = self
        asked.readings = nil
        return asked
    }

    // MARK: - Actions - Choices

    /// Opens Settings at `destination`.
    func openSettings(_ destination: BrowserSettingsDestination) {
        content?.model.settings.open(at: destination)
    }
}

extension MobileCommandActions: BrowserCommandRunner {
    func perform(_ command: BrowserCommand, inSpace spaceID: UUID) {
        var asked = self
        asked.spaceID = spaceID
        asked.perform(command)
    }
}
