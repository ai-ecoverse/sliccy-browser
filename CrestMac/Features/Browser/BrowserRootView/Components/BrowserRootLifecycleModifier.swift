import Foundation
import SwiftUI

struct BrowserRootLifecycleModifier: ViewModifier {
    let model: BrowserRootModel
    let persistSidebarWidth: @MainActor (Double) -> Void
    @Binding var storedSidebarWidth: Double

    init(
        model: BrowserRootModel,
        storedSidebarWidth: Binding<Double>,
        persistSidebarWidth: @escaping @MainActor (Double) -> Void = { _ in }
    ) {
        self.model = model
        self.persistSidebarWidth = persistSidebarWidth
        _storedSidebarWidth = storedSidebarWidth
    }

    /// Each observer reads only the state it follows in a modifier of its
    /// own, so showing another tab re-evaluates the observers of the
    /// selection, the page and the session, and leaves the rest of the
    /// window's lifecycle, and the content below it, as it was.
    func body(content: Content) -> some View {
        content
            .task {
                await model.prepareBrowser()
            }
            .modifier(BrowserRootWindowFocusObserver(model: model))
            .modifier(BrowserRootSelectionFollower(model: model))
            .modifier(BrowserRootPageMetadataObserver(model: model))
            .modifier(BrowserRootSessionFollower(model: model))
            .modifier(
                BrowserRootChromeObserver(
                    model: model,
                    storedSidebarWidth: $storedSidebarWidth,
                    persistSidebarWidth: persistSidebarWidth
                )
            )
    }
}

private struct BrowserRootWindowFocusObserver: ViewModifier {
    let model: BrowserRootModel

    func body(content: Content) -> some View {
        content.onChange(of: model.isWindowFocused, initial: true) { _, isFocused in
            model.hostWindowFocusChanged(isFocused)
        }
    }
}

private struct BrowserRootSelectionFollower: ViewModifier {
    let model: BrowserRootModel

    func body(content: Content) -> some View {
        content.modifier(
            BrowserRootSelectionObserver(
                selection: model.selectionSnapshot,
                lock: model.selectedSpaceIsLocked,
                // A window with no locked-Space arrangement of its own has
                // nothing to do about a lock that is already up when it
                // appears; `prepareBrowser` settles that case.
                evaluatesLockInitially: false,
                selectionChanged: synchronizeSelection,
                lockChanged: { _, _ in
                    model.synchronizeAfterLockChange()
                }
            )
        )
    }

    /// A Space change and a tab change are different work, so the transition is
    /// split here rather than inside the observer: moving Space resets the
    /// address field and leaves the page swap to the content selection policy,
    /// while a tab change performs it. A tab that joins the shown split changes
    /// neither, and only needs its page.
    private func synchronizeSelection(
        _ previous: BrowserRootSelectionSnapshot,
        _ current: BrowserRootSelectionSnapshot
    ) {
        if previous.spaceID != current.spaceID {
            model.synchronizeAfterSpaceChange()
        } else if previous.tabID != current.tabID {
            model.synchronizeAfterSelectionChange()
        } else if !current.cardIDs.allSatisfy(previous.cardIDs.contains) {
            model.synchronizeAfterCardJoined()
        }
    }
}

private struct BrowserRootPageMetadataObserver: ViewModifier {
    let model: BrowserRootModel

    func body(content: Content) -> some View {
        content
            .onChange(of: model.browser.shownTab?.url) { model.synchronizePageMetadata() }
            .onChange(of: model.pages.activePage?.live.displayURL) {
                model.synchronizePageMetadata()
            }
            .onChange(of: model.pages.peekPage?.live.displayURL) {
                model.synchronizePageMetadata()
            }
    }
}

private struct BrowserRootSessionFollower: ViewModifier {
    let model: BrowserRootModel
    /// Nil until the session is first followed, which is when blocking is first
    /// reconciled. Following the session already gives every page its tab's
    /// icon and its Space's password preference.
    @State private var contentBlockingState: BrowserContentBlockingSessionState?

    func body(content: Content) -> some View {
        content
            .onChange(of: model.browser.sessionRevision, initial: true) {
                model.browser.followSession()
                contentBlockingState = currentContentBlockingState
                model.reconcilePages()
            }
            // Blocking holds for every Space alike, so the device's level
            // reaches the pages without any change to the session.
            .onChange(of: model.browser.core.state.contentBlockingPolicy) {
                contentBlockingState = currentContentBlockingState
            }
            .onChange(of: contentBlockingState, initial: true) { _, state in
                if state != nil { model.reconcileContentBlocking() }
            }
            .onChange(of: model.browser.core.state.contentRuleLists) {
                model.reloadContentBlocking()
            }
            .onChange(of: model.browser.core.state.blockingSites) {
                model.reconcileContentBlocking()
            }
    }

    private var currentContentBlockingState: BrowserContentBlockingSessionState {
        BrowserContentBlockingSessionState(
            workspace: model.browser.workspaceModel, policy: model.browser.core.state.contentBlockingPolicy)
    }
}

private struct BrowserRootChromeObserver: ViewModifier {
    let model: BrowserRootModel
    @Binding var storedSidebarWidth: Double
    let persistSidebarWidth: @MainActor (Double) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .onChange(of: storedSidebarWidth) { _, width in
                model.restoreSidebarWidth(CGFloat(width))
                persistSidebarWidth(width)
            }
            .onChange(of: BrowserLayoutGrid.spacedGap) {
                model.reportRoom()
            }
            .onChange(of: LayoutPinRows.current, initial: true) {
                model.reportRoom()
            }
            .onChange(of: model.chrome.columnVisibility) {
                model.columnVisibilityChanged(reduceMotion: reduceMotion)
            }
            .onChange(of: model.chrome.isFloatingSidebarPresented) {
                model.floatingSidebarPresentationChanged()
            }
            .onChange(of: model.lockedSpaceIDs, initial: true) { _, spaceIDs in
                model.relockProtectedSpaces(spaceIDs)
            }
    }
}
