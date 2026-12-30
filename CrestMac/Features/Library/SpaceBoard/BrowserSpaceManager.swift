import AppKit
import SwiftUI

/// The Space manager: its own place, where every Space is managed, apart
/// from every Space and tab and from the sidebar. The window crossfades cleanly
/// into it without resizing or reflowing the live web page: the Space
/// manager's ground fades in over the window with its bar while every Space's
/// card slides in from the window's trailing edge at its own size.
/// Its bar holds
/// its options, a new Space and Done. Closing runs back, uncovering the
/// window as it stood. Escape closes a Space's settings beside its card, and
/// then the Space manager, as Done, Show Spaces and the Library's Spaces tile
/// do. Its cards slide in at the pace the person chose in its options, or lie
/// in place from the start where they chose none.
struct BrowserSpaceManager: View {
    // MARK: - Variables

    let model: BrowserRootModel

    /// What the board carries, kept from one opening to the next.
    @State private var drag = BrowserSpaceBoardDrag()
    /// The cards show their Spaces' tabs: the Library stays in the window's
    /// sidebar, so theirs never opens.
    @State private var utilityPresentation = BrowserUtilityPresentationState()
    /// The part of the board the cards show through, which the sidebar's
    /// drag clips their rows and columns to.
    @State private var dropViewportID = UUID()
    @Namespace private var commandSurfaceNamespace
    @Namespace private var tabPromotionNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var browser: BrowserStore { model.browser }
    private var state: BrowserSpaceManagerState { model.spaceManager }

    var body: some View {
        let shows = browser.showsSpaceManager
        ZStack {
            if state.isPresented { stage }
        }
        .onChange(of: shows, initial: true) { _, shows in
            if shows { open() } else { dismiss() }
        }
        .onChange(of: state.isPresented, initial: true) { _, isPresented in
            if isPresented { model.spaceBoardDrag = drag } else { stopDragging() }
            model.chrome.notices.setUnderSpaceManager(isPresented)
        }
        .onDisappear { stopDragging() }
        .browserSpaceGroupChangeConfirmation(
            Bindable(drag).pendingGroupChange, browser: browser, spaceAccess: model.spaceAccess
        )
        .browserSpaceDeletionConfirmation(
            Bindable(model.spaceManager).pendingDeletion, browser: browser, spaceAccess: model.spaceAccess,
            dataDeleter: browser.family.spaceDataDeleter ?? model.pages
        )
    }

    /// The stage that lays the Space manager out and moves it, with what it
    /// shows now.
    private var stage: BrowserSpaceManagerStage {
        let spaces = browser.availableSpaces
        let available = Set(spaces.map(\.id))
        let groups = browser.spaceGroups.map { $0.map(\.id).filter(available.contains) }.filter { !$0.isEmpty }
        return BrowserSpaceManagerStage(
            model: model, drag: drag, spaces: spaces, groups: groups,
            editedID: state.editedSpaceID.flatMap { available.contains($0) ? $0 : nil }, cardWidth: model.sidebarWidth,
            covers: state.covers, showsBoard: state.showsBoard, hidesWindow: state.hidesWindow,
            isPresented: state.isPresented, pace: BrowserSpaceManagerPace.chosen(reducesMotion: reduceMotion),
            utilityPresentation: utilityPresentation, dropViewportID: dropViewportID,
            commandSurfaceNamespace: commandSurfaceNamespace, tabPromotionNamespace: tabPromotionNamespace,
            close: close)
    }

    // MARK: - Actions - Presenting

    /// Puts the Space manager over the window and moves the crossfade toward
    /// it, which the stage plays as the cards slide in, then hides the
    /// window's own view under it.
    private func open() {
        guard !state.isPresented || !state.covers else { return }
        state.beginPresenting()
        state.cover(true)
        if BrowserSpaceManagerPace.chosen(reducesMotion: reduceMotion).isInstant { state.finishCovering() }
    }

    /// Moves the crossfade back toward the window, which the stage plays
    /// before it takes the Space manager away.
    private func dismiss() {
        guard state.isPresented else { return }
        state.revealWindow()
        state.cover(false)
    }

    /// Puts back what the board carries, closes the Space settings beside a
    /// card, or else the Space manager in the window.
    private func close() {
        guard !drag.isDragging, !drag.rows.sidebarReorderState.hasLiftInFlight else {
            CrestMotion.perform(.collection) { letGo() }
            return
        }
        guard state.editedSpaceID == nil else {
            state.stopEditing()
            return
        }
        browser.presentSpaceManager(false)
    }

    /// Lets go of whatever the board carries, and takes its drag back from
    /// the window, as the Space manager goes. A board that carries nothing
    /// changes nothing its cards read.
    private func stopDragging() {
        letGo()
        if model.spaceBoardDrag === drag { model.spaceBoardDrag = nil }
    }

    /// Puts the carried card or row back where it was picked up.
    private func letGo() {
        if drag.isDragging { drag.cancel() }
        let rows = drag.rows.sidebarReorderState
        if rows.hasLiftInFlight { rows.cancel() }
    }
}

/// The window's own view while the Space manager comes and goes: it stays at
/// its exact 1:1 size and geometry so the live Chromium or WebKit page never
/// resizes, reflows, or reparents during the crossfade, goes out of reach while
/// the Space manager stands over it, and hides once the opaque canvas covers it.
struct BrowserSpaceManagerRecede: ViewModifier {
    let state: BrowserSpaceManagerState
    var guardsContent = true

    func body(content: Content) -> some View {
        let guards = guardsContent && state.isPresented
        content
            .opacity(state.hidesWindow ? 0 : 1)
            .allowsHitTesting(!guards)
            .accessibilityHidden(guards)
    }
}

/// Settings' ground behind the window's own view once the Space manager hides
/// the window underneath, ensuring the window keeps an opaque canvas backing.
struct BrowserSpaceManagerBackdrop: View {
    let state: BrowserSpaceManagerState

    var body: some View {
        if state.hidesWindow {
            CrestBrandTheme.canvas
                .modifier(BrowserSpaceBoardWindowScheme())
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// The Space manager's bar along the window's top, beside the window's
/// buttons, which stand at its leading end while it shows: its name, and its
/// options, a new Space and Done at its far end. Its empty parts move the
/// window, as a title bar does.
struct BrowserSpaceManagerBar: View {
    let model: BrowserRootModel
    let addSpace: () -> Void
    let done: () -> Void

    var body: some View {
        let metrics = BrowserInteractionCapabilities().navigationControlMetrics
        HStack(spacing: CrestSpacing.small) {
            Text("Spaces")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: CrestSpacing.small)
            HStack(spacing: CrestSpacing.small) {
                BrowserSpaceManagerOptionsButton()
                Button("New Space", systemImage: "plus", action: addSpace)
                    .buttonStyle(CrestButtonStyle(role: .secondary))
                    .disabled(model.browser.isTemporaryWorkspace)
                    .accessibilityIdentifier("space-manager-new-space")
                Button("Done", action: done)
                    .buttonStyle(CrestButtonStyle(role: .primary))
                    .accessibilityIdentifier("space-manager-done")
            }
            .background {
                BrowserWindowTitleBarControlArea()
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, metrics.leadingAccessoryStart(besideWindowControls: true))
        .padding(.trailing, BrowserSpaceBoardMetrics.margin)
        .frame(height: BrowserChromeLayout.sidebarTitlebarHeight)
        .modifier(BrowserWindowControlsCenterLine(bandCenterY: BrowserChromeLayout.sidebarTitlebarHeight / 2))
        .background { BrowserWindowTitleBarSurface(customizesLayout: false) }
        .modifier(BrowserSpaceBoardWindowScheme())
    }
}
