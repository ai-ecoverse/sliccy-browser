import SwiftUI
import UIKit

extension MobileBrowserCommandContext {
    /// The on-screen direction resolved against this shell's layout, so the
    /// hardware-keyboard menu and the launcher ask the same question.
    func canMoveFocusedSplitCard(
        _ direction: BrowserSplitCardMoveDirection
    ) -> Bool {
        canMoveFocusedSplitCard(
            direction.memberOffset(layoutDirection: layoutDirection)
        )
    }

    func moveFocusedSplitCard(_ direction: BrowserSplitCardMoveDirection) {
        moveFocusedSplitCard(
            direction.memberOffset(layoutDirection: layoutDirection)
        )
    }

    /// The palette's commands and actions in this window, each with the keys
    /// the menu bar binds in `shortcuts`, or without any where it is nil, as
    /// with no keyboard attached.
    @MainActor
    func paletteRegistry(shortcuts: BrowserShortcutStore?) -> BrowserCommandPaletteCommandRegistry {
        BrowserCommandPaletteCommandRegistry(
            keyCaps: { MobileBrowserCommand.bindsKeys(of: $0) ? shortcuts?.keyCaps(for: $0) ?? [] : [] },
            perform: { perform($0) },
            openSettings: {
                openSettings($0)
                return true
            },
            copy: { UIPasteboard.general.string = $0 }
        )
    }

    /// Toggles content blocking for the page the window shows, which finishes
    /// on its own once the engine applies it.
    @MainActor
    func beginTogglingContentBlocking() {
        Task { await toggleContentBlocking() }
    }

    /// Clears what the active page's site keeps in `category`, without
    /// waiting for it.
    @MainActor
    func beginClearingSiteData(_ category: BrowsingDataCategory) {
        Task { await clearSiteData(category) }
    }

    /// Whether the window can run `command` now, which the palette, the
    /// hardware-keyboard menu and Site Controls all ask: the device offers it,
    /// what the window shows allows it or the command says why it doesn't, and
    /// so does the command itself.
    @MainActor
    func canPerform(_ command: BrowserCommand) -> Bool {
        guard isOffered(command), let performed = MobileBrowserCommand.of(command), performed.isEnabled(self)
        else { return false }
        return performed.explainsRefusal || isAllowed(command)
    }

    /// Where the numbered `command` leads now, or nil while it would leave the
    /// window as it is.
    @MainActor
    func selection(of command: BrowserCommand?) -> NumberedSelection? {
        guard let command, opensPageFromTabViewer || isAllowed(command) else { return nil }
        return numberedSelections[command]
    }

    /// Runs `command` as the platform does, when it can run now.
    @MainActor
    @discardableResult
    func perform(_ command: BrowserCommand) -> Bool {
        guard canPerform(command) else { return false }
        MobileBrowserCommand.of(command)?.run(self)
        return true
    }
}
