import SwiftUI

/// Keeps what the core last said of a window's commands, which every view
/// there draws, for as long as the window's own state stays the same. The
/// rest of what the commands read is observed.
@MainActor
final class MobileCommandReadingsCache {
    // MARK: - Types

    /// What of the window only its views know, each change of which asks the
    /// core anew.
    private struct Place: Equatable {
        let layoutDirection: LayoutDirection
        let presentation: MobileBrowserPresentation
        let showsPalette: Bool
        let showsPageToolbar: Bool
        let list: BrowserUtilitySurface?
    }

    // MARK: - Variables

    private var kept: (place: Place, readings: CommandReadingsModel)?

    // MARK: - Actions - Reading

    /// The commands of the window `content` draws, answering from what is
    /// kept.
    func commands(of content: MobileBrowserRootContent) -> MobileCommandActions {
        var actions = MobileCommandActions(performer: content.model.performer, content: content)
        let place = Place(
            layoutDirection: content.layoutDirection, presentation: content.presentation,
            showsPalette: content.commandPaletteMode != nil, showsPageToolbar: content.showsCompactPageToolbar,
            list: content.shownList)
        if kept?.place != place {
            kept = (place, CommandReadingsModel(core: content.browser.core, context: { [actions] in actions.context }))
        }
        actions.readings = kept?.readings
        return actions
    }

    /// Lets go of the window's views, which keep the model that keeps this.
    func forget() {
        kept = nil
    }
}
