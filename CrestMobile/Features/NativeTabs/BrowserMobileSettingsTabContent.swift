import Observation
import SwiftUI

struct BrowserSettingsTabContent {
    let makeView: @MainActor (BrowserNativeTabRuntime) -> MobileBrowserSettingsView
}

@Observable @MainActor
final class MobileBrowserSettingsState {
    // MARK: - Variables

    var searchText = ""

    /// The page open over the list where Settings shows one at a time, or
    /// beside it where both fit, and none while only the list shows.
    var path: [BrowserSettingsDestination] = [] {
        didSet {
            if let destination = path.last { lastOpened = destination }
        }
    }

    /// The page last open, or none until one is.
    private(set) var lastOpened: BrowserSettingsDestination?

    /// The page shown beside the list where both fit: the last one opened.
    var selection: BrowserSettingsDestination { lastOpened ?? .general }

    // MARK: - Actions - Pages

    /// Opens a page, however much room Settings has: a window that narrows
    /// keeps it on show, and one that widens shows it beside the list.
    func show(_ destination: BrowserSettingsDestination) {
        path = [destination]
    }

    /// Goes back to the list, where Settings shows one at a time.
    func showList() {
        path = []
    }

    /// Takes over what other Settings show, as a sheet's become a tab's.
    func adopt(_ other: MobileBrowserSettingsState) {
        searchText = other.searchText
        lastOpened = other.lastOpened
        path = other.path
    }
}
