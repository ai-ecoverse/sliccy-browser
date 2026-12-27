import SwiftUI

extension MobileBrowserRootContent {
    // MARK: - Actions - Window

    /// The browser in a wide window: the sidebar beside its page, as `layout`
    /// stands them.
    func regularSurface(
        _ layout: MobileRegularWindowLayout, _ commandContext: MobileBrowserCommandContext
    ) -> some View {
        let pieces = layoutPieces
        let sidebarIsDocked = layout.docksSidebar(at: navigation.visibleRegularSidebarPresentation)
        // Cards under the page leave it every edge of the window.
        let sidebarStandsBesidePage = sidebarIsDocked && layout.standsSidebarBesidePage
        return MobileRegularBrowserLayout(
            layout: layout,
            sidebarPresentation:
                navigation.visibleRegularSidebarPresentation,
            preferredSidebarWidth: model.sidebarWidthBinding,
            reduceTransparency: reduceTransparency,
            layoutDirection: layoutDirection,
            space: browser.shownSpace,
            spaces: browser.availableSpaces,
            showSidebar: showRegularSidebar,
            // The layout editor has a button of its own for the sidebar.
            restoreSidebar: model.windowLayout.editing.isActive ? nil : restoreRegularSidebar,
            commitSidebarWidth: commitRegularSidebarWidth,
            sidebarTakesTyping: sidebarInteraction.takesTyping,
            pageStaysForKeyboard: pageStaysForKeyboard,
            sidebar: MobileBrowserSidebarSurface(
                browser: browser,
                pages: pages,
                spaceAccess: spaceAccess,
                utilityPresentationStyle: .inline,
                showsPageBackdrop: false,
                reservesBottomChromeInset: false,
                presentsSelectedSpacePage: true,
                sidebarToggleAction: navigation.regularSidebarToggleAction,
                usesNativeNavigationTransition: false,
                compactChromeNamespace: compactChromeNamespace,
                commandPaletteHandoff: commandPaletteHandoff,
                tabPromotionNamespace: tabPromotionNamespace,
                address: model.addressBinding,
                isAddressEditing: $isAddressEditing,
                activateAddress: openLocation,
                selectTab: selectTab,
                presentSettings: model.openSettings,
                submitAddress: submitAddress,
                openURL: openURL,
                openNewTab: beginNewTab,
                showsBottomSpaceSwitcher: true,
                compactPageIsFullyPresented: false,
                listIsOnScreen: navigation.regularSidebarIsPresented && layout.hasSidebar,
                togglePrivateBrowsing: togglePrivateBrowsing,
                closePrivateBrowsing: closePrivateBrowsing,
                toggleSidebar: toggleRegularSidebar,
                showsSidebarToggle: true,
                sidebarIsPresented:
                    navigation.regularSidebarIsPresented && layout.hasSidebar,
                sidebarIsDocked:
                    navigation.regularSidebarStandsDocked,
                utilityPresentation:
                    navigation.utilityPresentation,
                outsideLinkCount: navigation.outsideLinkCount
            )
            .environment(\.browserSettingsUsesLiveSidebar, sidebarIsDocked)
            .environment(
                \.mobileSideArrangement,
                layout.placement.map { MobileSideArrangement($0, pieces: pieces) }
            )
            .modifier(
                BrowserPlatformObservedTapModifier(claimsTaps: true) {
                    navigation.handleRegularSidebarInteraction()
                }
            )
            // Never zero: this rides over the rows, and a drag that
            // begins on touch-down takes the press the reorder lift
            // needs.
            .simultaneousGesture(
                DragGesture(
                    minimumDistance: MobileBrowserChromeLayout
                        .transientSidebarKeepAliveDistance
                ).onChanged { _ in
                    navigation.handleRegularSidebarInteraction()
                }
            ),
            detail: MobileLayoutPageFrame(
                placement: layout.placement, dockedEdge: sidebarStandsBesidePage ? layout.sidebarEdge : nil,
                context: pieces
            ) {
                regularPageSurface(
                    adjoinsSidebar: sidebarStandsBesidePage,
                    commands: commandContext.paletteRegistry(shortcuts: shownShortcuts)
                )
                // A Quick Window has the page's place, so the page under
                // it gives up the keyboard.
                .transformEnvironment(\.spaceContentIsInteractive) {
                    [covered = transientBrowsing.quickWindowRequest != nil] isInteractive in
                    if covered { isInteractive = false }
                }
                .modifier(MobileCoveredContent(isCovered: transientBrowsing.coversShownPage(in: browser)))
                .overlay {
                    MobileTransientBrowsingOverlay(
                        browser: browser, pages: pages, coordinator: transientBrowsing,
                        spaceAccess: spaceAccess, didPromote: model.activateSelectedTab)
                }
                .clipped()
                .environment(\.browserSettingsUsesLiveSidebar, sidebarIsDocked)
            }
        )
        .environment(\.browserSidebarEdge, layout.placement == nil ? nil : layout.sidebarEdge)
        .modifier(
            MobileSidebarPointerReveal(
                navigation: navigation,
                sidebarWidth: layout.sidebarWidth,
                sidebarOnRight: (layout.sidebarEdge == .trailing) == (layoutDirection == .leftToRight),
                // The palette keeps out a sidebar it opened over, and
                // lets none come out under it. Cards on a half of their own
                // are put away until the person asks for them.
                isAllowed: layout.hasSidebar && layout.offeredCardsHalf == nil
                    && (!isCommandPaletteShown || navigation.isRegularSidebarRevealedByPointer)
                    && !model.showsSettings && transientBrowsing.quickWindowRequest == nil
                    && !model.windowLayout.editing.isActive,
                keepsSidebarVisible: keepsSidebarVisible || isCommandPaletteShown
            )
        )
        .onChange(of: layout.splitsPagesAtFold, initial: true) { _, splits in
            navigation.adaptToFoldedSplit(splits)
        }
        .onChange(of: layout.offeredCardsHalf, initial: true) { previous, half in
            navigation.adaptToCardsHalf(half)
            // A tab being carried has nowhere to go once its list moves.
            if previous != half { sidebarInteraction.cancel() }
        }
        .onChange(of: model.windowLayout.editing.isActive) { _, isEditing in
            navigation.sidebarWhileEditing = isEditing ? .docked : nil
            if isEditing { clearPageForEditor() }
        }
        .onChange(of: model.windowLayout.editing.hidesSidebar) { _, hidesSidebar in
            guard model.windowLayout.editing.isActive else { return }
            navigation.sidebarWhileEditing = hidesSidebar ? .collapsed : .docked
        }
        // The width a drag in the editor came to rest at is the window's own,
        // as one the sidebar's edge was dragged to is.
        .onChange(of: model.windowLayout.editing.settledSidebarWidth) { _, width in
            if let width { commitRegularSidebarWidth(width) }
        }
        .overlay {
            MobileRegularDownloadFeedbackLayer(
                triggerFrameInGlobal: navigation.utilityPresentation
                    .triggerFrameInGlobal,
                sidebarIsPresented:
                    navigation.regularSidebarIsPresented && layout.hasSidebar
                    || layout.placement?.keepsInView(.toggleLibrary) == true,
                downloadCenter: pages.downloadCenter,
                profileID: browser.shownSpace?.profileID,
                spaceID: browser.shownSpace?.id
            )
        }
        .overlay {
            // A card shows its page already.
            if layout.cardsHalf == nil {
                MobileTabPreviewLayer(
                    preview: sidebarInteraction.tabPreview, pages: pages, spaceAccess: spaceAccess,
                    sidebarEdge: sidebarIsDocked
                        ? layout.sidebarWidth : BrowserSidebarPresentation.floatingCardInset + layout.sidebarWidth)
            }
        }
        .overlay {
            if let placement = layout.placement {
                MobileLayoutEditorLayer(model: model.windowLayout, placement: placement, context: pieces)
            }
        }
    }

    // MARK: - Actions - Layout

    /// Whether the keyboard covers the foot of the page rather than shortening
    /// it. On an iPad a web page keeps its height, so nothing in it moves as a
    /// field is typed into, and WebKit scrolls to a field the keyboard would
    /// cover. Anything else, such as the Start Page, stands clear of the
    /// keyboard, and so does a split that shows Settings or another tab Crest
    /// draws itself, which can't scroll out from under it.
    ///
    /// A window that isn't active moves for no keyboard. The system hides the
    /// keyboard as Crest leaves and counts it again just before it takes the
    /// picture of the window it shows as Crest comes back, which would catch
    /// the page part-way through a move.
    private var pageStaysForKeyboard: Bool {
        if scenePhase != .active { return true }
        guard !Self.isPhone, !transientBrowsing.coversShownPage(in: browser) else { return false }
        let cards = browser.shownCards
        guard cards.count > 1 else {
            return PagePresentation.of(browser.shownTab?.surface, page: model.selectedPage) == .livePage
        }
        return !cards.contains { PagePresentation.of($0.surface, page: nil) == .nativeContent }
    }

    /// Closes what lies over the page or its sidebar as the window's editor
    /// opens, and ends picking there. A Quick Window stays under it, since it
    /// would lose its page.
    private func clearPageForEditor() {
        dismissCommandPalette()
        presentedListSheet = nil
        transientBrowsing.dismissPeek()
        if let page = model.selectedPage, page.isFindPresented { page.dismissFind() }
        if browser.tabMultiSelection.isPicking { browser.tabMultiSelection.clear() }
    }

    /// What the pieces of the window's layout draw from and act on.
    private var layoutPieces: MobileLayoutPieceContext {
        MobileLayoutPieceContext(
            model: model,
            address: model.addressBinding,
            isAddressEditing: $isAddressEditing,
            chromeNamespace: compactChromeNamespace,
            tabPromotionNamespace: tabPromotionNamespace,
            commandPaletteHandoff: commandPaletteHandoff,
            libraryIsOpen: navigation.utilityPresentation.surface != nil || presentedListSheet != nil,
            toggleLibrary: toggleRegularLibrary,
            openLibraryList: { presentation.presentList($0, in: self) },
            openLocation: openLocation,
            submitAddress: submitAddress,
            openNewTab: beginNewTab,
            selectTab: selectTab,
            reopenClosedTab: reopenClosedTab,
            selectSpace: { _ = model.selectSpaceFromCommand($0, beforeSynchronization: prepareForSpaceSwitch) },
            toggleSidebar: toggleRegularSidebar,
            togglePrivateBrowsing: togglePrivateBrowsing
        )
    }

    /// Opens the Library on all it keeps, or puts it away, down the sidebar or
    /// in the sheet a window without one shows it in.
    private func toggleRegularLibrary() {
        if presentedListSheet != nil {
            presentedListSheet = nil
        } else if navigation.utilityPresentation.surface != nil {
            navigation.utilityPresentation.dismiss()
        } else {
            presentation.presentList(.library, in: self)
        }
    }

    // MARK: - Actions - Page

    /// The expanded detail area, which slides with the sidebar's Space pager.
    /// The container decides whether it adjoins a docked sidebar, while the
    /// page and split composition stay identical.
    func regularPageSurface(
        adjoinsSidebar: Bool,
        commands: BrowserCommandPaletteCommandRegistry
    ) -> MobileSpacePageStage<MobileRegularPageSurface> {
        MobileSpacePageStage(
            model: model,
            adjoinsSidebar: adjoinsSidebar,
            usesBorderlessPageFrame: usesBorderlessPageFrame,
            shown: shownRegularPageSurface(adjoinsSidebar: adjoinsSidebar, commands: commands)
        )
    }

    private func shownRegularPageSurface(
        adjoinsSidebar: Bool,
        commands: BrowserCommandPaletteCommandRegistry
    ) -> MobileRegularPageSurface {
        MobileRegularPageSurface(
            model: model,
            adjoinsSidebar: adjoinsSidebar,
            isCovered: transientBrowsing.coversShownPage(in: browser),
            usesBorderlessPageFrame:
                usesBorderlessPageFrame,
            address: model.addressBinding,
            isAddressEditing: $isAddressEditing,
            addressFocusRequest: addressFocusRequest,
            isCommandPalettePresented: commandPaletteMode != nil,
            commands: commands,
            compactToolbarIsHidden: navigation.compactToolbarIsHidden,
            submitAddress: submitAddress,
            beginNewTab: beginNewTab,
            showTabViewer: showTabViewer,
            hideCompactToolbar: navigation.hideCompactToolbar,
            showCompactToolbar: navigation.showCompactToolbar,
            showSwipedTab: showSwipedTab,
            compactTransitionEnded: finishCompactTransition
        )
    }
}
