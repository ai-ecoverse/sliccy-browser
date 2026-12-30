import SwiftUI

/// What the core can't know of the window a command runs in, said once for
/// every command.
extension MobileCommandActions {
    /// Where the commands run now.
    var context: CommandContext {
        guard let content else {
            return CommandContext(layoutDirection: .leftToRight, fromKeys: false)
        }
        return CommandContext(
            windowID: performer.browser.windowID, pageID: content.commandPage?.corePage.id,
            layoutDirection: content.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight,
            pageFacts: content.pageFacts, spaceID: spaceID, inFront: content.inFront, fromKeys: false,
            on: content.turnedOn)
    }
}

extension MobileBrowserRootContent {
    // MARK: - Variables

    /// The Peek open over the shown tab, which shows in front of it. A Peek
    /// still staged by a held link is not open yet, and a locked Space shows
    /// none.
    private var peekPage: MobileBrowserPage? {
        guard !model.selectedSpaceIsLocked, let tab = browser.shownTab else { return nil }
        return model.pages.host.peekPage(over: tab.id) {
            $0.isSelected(in: browser) && transientBrowsing.presentationPhase(for: $0) == .committed
        }
    }

    /// The page the page commands act on: the Peek open over the shown tab,
    /// or else the tab's own page.
    var commandPage: MobileBrowserPage? { peekPage ?? model.selectedPage }

    /// What the command page and the shown page beneath it say of themselves,
    /// and the window of the room it has.
    fileprivate var pageFacts: CommandPageFacts {
        let (page, shown) = (commandPage, model.selectedPage)
        return CommandPageFacts(
            hasDocument: page?.live.documentURL != nil,
            currentZoom: page.map { Double($0.pageZoom) },
            canToggleReaderMode: shown?.readerModeState.canToggle == true,
            isReaderModeActive: shown?.readerModeState.isActive == true,
            canFindAgain: page?.canFindAgain == true,
            hasDeveloperViewport: false,
            isDeveloperModeEnabled: false,
            canCapture: false,
            canOpenNextExtension: false,
            canAddToHomeScreen: !browser.isPrivateBrowsing && page?.canAddToHomeScreen == true,
            canHideToolbar: presentation.presentsPageOverTabViewer && showsCompactPageToolbar,
            lacksToolbarRoom: lacksToolbarRoom)
    }

    /// Whether the page fills the window to its edges, which leaves its
    /// toolbars no room.
    var lacksToolbarRoom: Bool {
        presentation.usesEdgeToEdgeWebViewport(sidebarPresentation: navigation.regularSidebarPresentation)
    }

    /// What stands in front of the tab, which the core orders. A Quick Window
    /// lies over the page here, so it closes as a Peek does.
    var inFront: [CommandFront] {
        var fronts: [CommandFront] = []
        if commandPaletteMode != nil { fronts.append(.palette) }
        if transientBrowsing.coversShownPage(in: browser) { fronts.append(.peek) }
        if navigation.defersPageActivation { fronts.append(.tabViewer) }
        return fronts
    }

    func standsInFront(_ front: CommandFront) -> Bool { inFront.contains(front) }

    /// What of the window a command turns on or off is on.
    fileprivate var turnedOn: [CommandSwitch] {
        var switches: [CommandSwitch] = []
        if model.selectedPage?.translation.showsToolbar == true { switches.append(.translationToolbar) }
        if showsSidebar { switches.append(.sidebar) }
        if let surface = shownList {
            switches.append(.library)
            if surface != .library { switches.append(surface.turns) }
        }
        return switches
    }

    /// Whether the window shows its sidebar: beside or over the page, or as a
    /// narrow window's tab viewer.
    private var showsSidebar: Bool {
        presentation.presentsPageOverTabViewer
            ? navigation.compactSidebarPresentation.showsSidebar : navigation.regularSidebarIsPresented
    }

    /// The Library's list the window shows, which a command for it puts away.
    /// A narrow window's tab viewer keeps its own behind the page.
    var shownList: BrowserUtilitySurface? {
        presentedListSheet?.surface
            ?? (presentation.presentsPageOverTabViewer ? nil : navigation.utilityPresentation.surface)
    }
}
