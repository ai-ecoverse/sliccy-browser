import SwiftUI

/// Keeps what the core last said of one place's commands, which every view
/// there draws, for as long as the views draw the same place.
@MainActor
final class BrowserCommandReadingsCache {
    // MARK: - Types

    /// What a kept answer was asked for. Another page in a Quick Window, or
    /// the other reading direction, is asked anew.
    private struct Place: Equatable {
        let layoutDirection: LayoutDirection
        let opensWindows: Bool
        let quickWindowPage: UUID?
    }

    // MARK: - Variables

    private var kept: (place: Place, readings: CommandReadingsModel)?

    // MARK: - Actions - Reading

    /// `actions` answering from what is kept.
    func reading(for actions: BrowserCommandActions) -> BrowserCommandActions {
        let place = Place(
            layoutDirection: actions.layoutDirection, opensWindows: actions.windows != nil,
            quickWindowPage: actions.quickWindowPage?.corePage.id)
        if kept?.place != place {
            kept = (place, CommandReadingsModel(core: actions.browser.core, context: { actions.context }))
        }
        var reading = actions
        reading.readings = kept?.readings
        return reading
    }
}
