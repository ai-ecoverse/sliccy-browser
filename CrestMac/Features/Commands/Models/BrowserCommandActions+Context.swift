import AppKit
import SwiftUI

/// What the core can't know of the place a command runs in, said once for
/// every command.
extension BrowserCommandActions {
    // MARK: - Variables

    /// Where the commands run now.
    var context: CommandContext {
        CommandContext(
            windowID: isInBrowserWindow ? browser.windowID : nil, pageID: commandPage?.corePage.id,
            layoutDirection: layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight, pageFacts: pageFacts,
            spaceID: spaceID, inFront: inFront, fromKeys: fromKeys, on: turnedOn)
    }

    /// What the command page and the shown page beneath it say of themselves.
    private var pageFacts: CommandPageFacts {
        let (page, shown) = (commandPage, shownPage)
        return CommandPageFacts(
            hasDocument: page?.live.documentURL != nil,
            currentZoom: page.map { Double($0.pageZoom) },
            canToggleReaderMode: shown?.readerModeState.canToggle == true,
            isReaderModeActive: shown?.readerModeState.isActive == true,
            canFindAgain: page?.canFindAgain == true,
            hasDeveloperViewport: page?.developerViewport != nil,
            isDeveloperModeEnabled: shown?.isDeveloperModeEnabled == true,
            canCapture: page?.canCapture == true,
            canOpenNextExtension: opensExtensions,
            canAddToHomeScreen: false,
            canHideToolbar: false,
            lacksToolbarRoom: false)
    }

    /// Whether the Space of the page in front, unlocked, has an extension
    /// whose popup Open Next Extension can open: a Quick Window's own Space,
    /// or the one the browser window shows.
    private var opensExtensions: Bool {
        guard let windows, let space = pageSpace, !spaceAccess.isLocked(space) else { return false }
        return windows.engineHost.opensExtensions(in: space, page: commandPage)
    }

    private var pageSpace: SpaceModel? {
        guard !isInBrowserWindow else { return browser.shownSpace }
        return quickWindowPage.flatMap {
            browser.spaceModel(matching: BrowserSpaceRuntimeAssignment(spaceID: $0.spaceID, profileID: $0.profileID))
        }
    }

    /// What stands in front of the tab, which the core orders. A Quick Window
    /// has a palette of its own.
    private var inFront: [CommandFront] {
        var fronts = windowsInFront
        if chrome.isCommandPalettePresented { fronts.append(.palette) }
        guard isInBrowserWindow else { return fronts }
        if chrome.layoutEditor != nil { fronts.append(.layoutEditor) }
        if chrome.showsUtilitySearch, let space = browser.shownSpace, !spaceAccess.isLocked(space) {
            fronts.append(.librarySearch)
        }
        if pages.hasOpenPeek { fronts.append(.peek) }
        if pages.closingSidebarSelection != nil { fronts.append(.sidebarSelection) }
        return fronts
    }

    /// What of the window a command turns on or off is on.
    private var turnedOn: [CommandSwitch] {
        var switches: [CommandSwitch] = []
        if commandPage?.isRegionCapturePresented == true { switches.append(.capture) }
        if shownPage?.translation.showsToolbar == true { switches.append(.translationToolbar) }
        guard isInBrowserWindow else { return switches }
        if chrome.columnVisibility != .detailOnly { switches.append(.sidebar) }
        if chrome.showsPageOnly { switches.append(.pageOnly) }
        if chrome.layoutEditor != nil { switches.append(.layoutEditor) }
        if let surface = chrome.utilityPresentation.surface {
            switches.append(.library)
            if surface != .library { switches.append(surface.turns) }
        }
        return switches
    }
}
