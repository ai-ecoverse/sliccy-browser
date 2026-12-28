import SwiftUI

/// Gives a region of a customized layout what its pieces draw from, and
/// draws the Library's flyout out of the Library button wherever the region
/// holds it.
struct BrowserLayoutRegionContent<Content: View>: View {
    // MARK: - Variables

    let model: BrowserRootModel
    let context: BrowserSidebarContext
    let plan: BrowserLayoutPlan
    let windowControls: BrowserWindowControlsAnchor
    let commandSurfaceNamespace: Namespace.ID
    /// Hears when something of the region's comes out over the page, or goes.
    var flyoutChanged: ((Bool) -> Void)? = nil
    @ViewBuilder let content: (BrowserLayoutPieceContext) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var libraryFlyout = BrowserSidebarLibraryFlyoutPresentation()
    @State private var spaceSelector = BrowserLayoutPlatePresentation()
    @State private var extensionsList = BrowserLayoutPlatePresentation()

    /// Whether the layout editor is open over the window.
    private var isUnderEditor: Bool { model.chrome.layoutEditor != nil }

    /// Whether something of the region's stands out over the page: the
    /// Library's flyout, the Space Selector's list or the Extensions list.
    private var showsFlyout: Bool {
        libraryFlyout.isShown || spaceSelector.phase.isListed || extensionsList.phase.isListed
    }

    // MARK: - Actions - Presentation

    /// What the region's pieces draw from.
    private var pieceContext: BrowserLayoutPieceContext {
        BrowserLayoutPieceContext(
            model: model, sidebar: context, plan: plan, windowControls: windowControls,
            commandSurfaceNamespace: commandSurfaceNamespace, libraryFlyout: libraryFlyout,
            spaceSelector: spaceSelector, extensionsList: extensionsList)
    }

    var body: some View {
        content(pieceContext)
            .overlayPreferenceValue(BrowserSidebarLibraryFlyout.CornerAnchor.self) { corner in
                // The layout editor draws the window's chrome for itself, the
                // Library's corner included, over this one.
                if let corner, !isUnderEditor {
                    GeometryReader { proxy in
                        BrowserSidebarLibraryCornerLayer(
                            context: context,
                            region: BrowserLayoutListRegion(
                                control: proxy[corner.bounds], form: corner.form, in: proxy, reading: layoutDirection),
                            presentation: libraryFlyout)
                    }
                }
            }
            .overlay {
                // The Space Selector's list grows out of its control over the
                // region, and the Library's pile.
                if spaceSelector.phase.isListed, !isUnderEditor {
                    GeometryReader { proxy in
                        BrowserLayoutSpaceSelectorList(
                            browser: model.browser, presentation: spaceSelector,
                            region: BrowserLayoutListRegion(of: spaceSelector, in: proxy, reading: layoutDirection),
                            selectSpace: context.selectSpace)
                    }
                }
            }
            .overlay {
                // The Extensions list grows out of its button over the region,
                // and the Library's pile.
                if extensionsList.phase.isListed, !isUnderEditor {
                    GeometryReader { proxy in
                        BrowserLayoutExtensionsList(
                            context: pieceContext, presentation: extensionsList,
                            region: BrowserLayoutListRegion(of: extensionsList, in: proxy, reading: layoutDirection))
                    }
                }
            }
            .animation(CrestMotion.utilityFanReveal.unlessReducingMotion(reduceMotion), value: libraryFlyout.isShown)
            .onChange(of: context.utilityPresentation.surface != nil) { _, isOpen in
                if isOpen { libraryFlyout.dismiss() }
            }
            .onChange(of: model.chrome.isCommandPalettePresented) { _, isPresented in
                if isPresented { closeLists() }
            }
            .onChange(of: isUnderEditor) { _, isUnder in
                if isUnder { dismissLists() }
            }
            .onChange(of: showsFlyout) { _, isShown in flyoutChanged?(isShown) }
            .onDisappear {
                if showsFlyout { flyoutChanged?(false) }
                dismissLists()
            }
    }

    // MARK: - Actions - Lists

    /// Folds the lists back onto their controls and hides the Library's, as
    /// the command palette opens over the window.
    private func closeLists() {
        libraryFlyout.dismiss()
        spaceSelector.close()
        extensionsList.close()
    }

    /// Takes away whatever the region has out over the page.
    private func dismissLists() {
        libraryFlyout.dismiss()
        spaceSelector.dismiss()
        extensionsList.dismiss()
    }
}
