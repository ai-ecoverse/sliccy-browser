import SwiftUI

/// The button that runs a piece's command, as the command says it draws
/// (``BrowserLayoutCommandDrawing``), some with more of their own: a page's
/// history behind Back and Forward, a local page's menu beside Reload, and
/// new files piling on Downloads and the Library. In the editor a button
/// draws its glyph where it stands, which does nothing of its own there, or
/// a picture of what it shows. One whose command a later Crest added keeps
/// its cell, empty. A group draws each of its buttons so
/// (``BrowserLayoutActionGroup``).
struct BrowserLayoutCommandRenderer: BrowserLayoutComponentRenderer, BrowserLayoutCommandDrawing {
    // MARK: - Static Variables

    /// What accessibility and tests find a plain button by where it went by a
    /// name of its own before it ran a command; any other goes by its
    /// command's.
    private static let identifiers: [BrowserCommand: String] = [
        .toggleSidebar: "browser-sidebar-toggle", .showSpaces: "space-manager-button",
    ]

    /// The narrowest a local page's menu stands beside Reload in a group,
    /// where its arrow still reads as one.
    private static let leastReloadMenuWidth: CGFloat = 5

    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    @Environment(\.browserWindowCommands) private var windowCommands
    /// The native view behind the Share button, which the share sheet comes
    /// out of.
    @State private var shareAnchor = BrowserLayoutAnchor()

    private var model: BrowserRootModel { slot.context.model }
    private var context: BrowserLayoutPieceContext { slot.context }
    private var part: BrowserLayoutPart { slot.piece.part }
    private var form: BrowserLayoutPieceForm { slot.form }
    private var plate: CGSize { slot.plate }

    // MARK: - Actions - Presentation

    var body: some View {
        if slot.piece.isGroup {
            BrowserLayoutActionGroup(slot: slot)
        } else if let command = part.command {
            command.drawn(by: self)
        } else if context.isInEditor {
            controlPicture(glyphSize: nil)
        } else {
            Color.clear.accessibilityHidden(true)
        }
    }

    /// The button for `command` outside the editor, dimmed while it can't
    /// run, and in it the button's glyph where it stands, which does nothing
    /// of its own there.
    @ViewBuilder private func live<Button: View>(
        _ command: BrowserCommand, glyphSize: CGFloat? = nil, @ViewBuilder _ button: () -> Button
    ) -> some View {
        if context.isInEditor {
            controlPicture(glyphSize: glyphSize)
        } else {
            button()
                .disabled(
                    windowCommands.map { !BrowserLayoutCommandAction.isReady(command, in: context, for: $0.actions) }
                        ?? true)
        }
    }

    /// What the button for `command` does here, opening what it opens out of
    /// `origin`.
    private func action(
        for command: BrowserCommand, origin: BrowserLayoutAnchor? = nil
    ) -> BrowserLayoutCommandAction {
        BrowserLayoutCommandAction(command: command, context: context, commands: windowCommands, origin: origin)
    }

    /// A control as the editor draws it: its glyph where the button stands,
    /// at `glyphSize` where its button draws it so, which does nothing of
    /// its own there.
    private func controlPicture(glyphSize: CGFloat?) -> some View {
        Label(String(localized: part.title), systemImage: context.plan.symbol(of: part))
            .labelStyle(.iconOnly)
            .font(glyphSize.map { .system(size: $0) })
            .foregroundStyle(.primary)
            .frame(width: plate.width, height: plate.height)
    }

    // MARK: - Actions - Commands

    /// The command's glyph. Share's sheet comes out of the button toward the
    /// window's middle.
    @ViewBuilder func plain(_ command: BrowserCommand) -> some View {
        live(command) {
            if command == .sharePage {
                actionButton(command, origin: shareAnchor)
                    .background { BrowserLayoutAnchorHost(anchor: shareAnchor) }
            } else {
                actionButton(command)
            }
        }
    }

    /// Back or Forward, with the page's history behind it. The control dims
    /// its own glyph, so the menu still opens where there is no page to go to.
    @ViewBuilder func historyStep(_ command: BrowserCommand) -> some View {
        if context.isInEditor {
            controlPicture(glyphSize: nil)
        } else {
            historyControl(command == .forward ? .forward : .back)
        }
    }

    /// Reload, or Stop while the page loads, with a local page's menu beside
    /// it. The editor draws its glyph as large as the button does.
    func reload(_ command: BrowserCommand) -> some View {
        live(command, glyphSize: metrics.reloadSymbolPointSize) { reloadControl }
    }

    /// The page's Site Controls, which the editor draws as it stands in for
    /// the address field.
    @ViewBuilder func siteControls(_ command: BrowserCommand) -> some View {
        if context.isInEditor {
            BrowserLayoutFieldStandIn(part: part, form: form)
        } else {
            siteControls
        }
    }

    /// The Library's button, which the editor draws as a picture of it, as
    /// does a page beside the shown one: the window's files pile on the shown
    /// page's alone.
    @ViewBuilder func library(_ command: BrowserCommand) -> some View {
        if context.isInEditor {
            BrowserLayoutLibraryPicture(context: context, controlSize: plate)
        } else if context.isBeside {
            libraryPicture(of: .library)
        } else {
            live(command) { library(of: .library, action: action(for: command)) }
        }
    }

    @ViewBuilder func downloads(_ command: BrowserCommand) -> some View {
        if context.isBeside {
            libraryPicture(of: .downloads)
                .disabled(!model.showsUtilityPane(in: context.plan))
        } else {
            live(command) { library(of: .downloads, action: action(for: command)) }
        }
    }

    /// The button of `surface` as it shows now, still, with the new files it
    /// carries piled on it.
    private func libraryPicture(of surface: BrowserUtilitySurface) -> some View {
        BrowserLayoutLibraryPicture(
            context: context, controlSize: plate, surface: surface,
            carriesDownloads: context.plan.carriesNewFiles(slot.piece), form: form)
    }

    func extensions(_ command: BrowserCommand) -> some View {
        live(command) {
            BrowserLayoutExtensionsButton(
                context: context, form: form, plate: plate, pressReach: slot.pressReach())
        }
    }

    // MARK: - Actions - Controls

    /// The button running `command` as its action says, opening what it opens
    /// out of `origin`, marked while what it shows is showing.
    private func actionButton(_ command: BrowserCommand, origin: BrowserLayoutAnchor? = nil) -> some View {
        let action = action(for: command, origin: origin)
        return BrowserLayoutGlyphButton(
            title: action.title, command: action.command, symbol: action.symbol, slot: slot, isSelected: action.isOn,
            action: action.perform
        )
        .symbolVariant(action.isOn ? .fill : .none)
        .accessibilityIdentifier(Self.identifiers[command] ?? command.name)
    }

    /// Works the page the page commands act on: a Peek open over the shown
    /// tab, or else the tab, which the pool brings back when its page went.
    private var navigationPort: BrowserSidebarNavigationPort {
        let pages = model.pages
        let commands = windowCommands?.actions
        let showHistory = { model.chrome.presentUtility(.history) }
        guard pages.peekPage == nil else {
            return BrowserSidebarNavigationPort(
                page: { pages.peekPage }, commands: { commands }, browser: model.browser,
                windowID: model.browser.windowID, showHistory: showHistory)
        }
        return BrowserSidebarNavigationPort(
            pages: pages, commands: commands, browser: model.browser, showHistory: showHistory)
    }

    private var metrics: BrowserSidebarNavigationControlMetrics {
        BrowserInteractionCapabilities().navigationControlMetrics
    }

    private func historyControl(_ direction: BrowserSidebarNavigationControl) -> some View {
        BrowserSidebarNavigationHistoryControl(
            direction: direction, port: navigationPort, metrics: metrics
        )
        .labelStyle(.iconOnly)
        .buttonStyle(
            CrestReachingButtonStyle(style: CrestChromeButtonStyle(controlSize: plate, pressReach: slot.pressReach()))
        )
    }

    /// Whether the page Reload acts on is a local one, whose reload offers a
    /// menu where there is room for one.
    private var isDeveloperMode: Bool {
        hasReloadMenuRoom && navigationPort.activeURL()?.isLocalDevelopmentAddress == true
    }

    /// Whether a menu has room beside Reload: what a group's cell leaves it,
    /// and none in a button of its own narrower than a unit.
    private var hasReloadMenuRoom: Bool {
        slot.isInGroup
            ? reloadMenuWidth >= Self.leastReloadMenuWidth : form.isHeld || plate.width >= BrowserLayoutPlan.unit
    }

    /// The room beside Reload's icon in the middle of its plate.
    private var roomBesideReload: CGFloat { max(0, plate.width - metrics.reloadSymbolPointSize) / 2 }

    /// How wide the menu beside Reload stands: in a group, no wider than the
    /// room beside the icon and what the cell's presses reach past it.
    private var reloadMenuWidth: CGFloat {
        min(
            metrics.reloadMenuControlSize.width,
            slot.isInGroup ? roomBesideReload + slot.pressReach().trailing : .infinity)
    }

    /// Reload with a local page's menu beside it. The two share a button's own
    /// column. In a group the icon stays in the middle of its cell, over the
    /// ones below it, and the menu lies over the cell's end and past it.
    private var reloadControl: some View {
        let port = navigationPort
        let hasMenu = isDeveloperMode
        let reach = slot.pressReach()
        let menuWidth = reloadMenuWidth
        let menuOverlap = slot.isInGroup ? min(menuWidth, roomBesideReload) : 0
        // How far the menu stands past the cell, which its presses then reach
        // that much less past.
        let menuOverhang = hasMenu && slot.isInGroup ? menuWidth - menuOverlap : 0
        return BrowserReloadControl(
            isLoading: port.isLoading(),
            isDeveloperMode: hasMenu,
            perform: port.perform,
            clearCookiesAndReload: port.clearCookiesAndReload,
            isEnabled: port.hasActivePage(),
            reloadControlSize: hasMenu && !slot.isInGroup
                ? CGSize(width: max(0, plate.width - menuWidth), height: plate.height)
                : plate,
            menuControlSize: CGSize(
                width: menuWidth, height: min(metrics.reloadMenuControlSize.height, plate.height)),
            menuOverlap: menuOverlap,
            pressReach: EdgeInsets(
                top: reach.top, leading: reach.leading, bottom: reach.bottom, trailing: reach.trailing - menuOverhang),
            symbolPointSize: metrics.reloadSymbolPointSize
        )
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: plate))
        .padding(.trailing, -menuOverhang)
    }

    /// How large the Site Controls' button stands: the field's own, or as
    /// much of it as its cell in a group has room for.
    private var siteControlSize: CGSize {
        let size = BrowserSiteControlMetrics.triggerSize
        return CGSize(width: min(size.width, plate.width), height: min(size.height, plate.height))
    }

    /// The Site Controls of the page a site's request waits on, or else of the
    /// page the page commands act on, standing on their own so its prompts
    /// have a place wherever the address field stands, or with none.
    @ViewBuilder private var siteControls: some View {
        if context.isBeside, context.showsSite {
            // Beside the shown page they only draw, as nothing asks from
            // there.
            BrowserSiteControlTrigger(
                isPresented: .constant(false), blockedPopupNotice: nil, size: siteControlSize)
        } else if !context.isBeside, let space = model.browser.shownSpace, let page = model.pages.promptPage,
            page.live.displayURL != nil,
            !model.browser.isDeleting(space.id)
        {
            BrowserSiteControlButton(
                configuration: BrowserSiteControlConfiguration(
                    page: page, space: space, selectedTabID: model.browser.selectedTabID(in: space.id),
                    presentationChanged: { model.chrome.utilityPresentation.setSiteControlPresented($0) },
                    contextMenuPresentationChanged: {
                        model.chrome.utilityPresentation.setSiteControlContextMenuPresented($0)
                    },
                    // In a bar that hides, the field asks instead, where
                    // one stands to.
                    presentsRequests: context.plan.siteRoute == nil || context.plan.asksFrom(slot.piece)),
                size: siteControlSize, pressReach: slot.pressReach(past: siteControlSize)
            )
            // A new page to ask for makes a new control, so the popover open
            // for one page never shows another's.
            .id(ObjectIdentifier(page))
            .waitingPromptHosts(of: model.pages)
        } else {
            Image(systemName: part.symbol)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }

    /// The button of `surface`, the Library or its downloads, lit while what
    /// it opens shows. New files pile on it, and its pointer lists them, where
    /// the core says they do: on Downloads where the layout places it.
    private func library(of surface: BrowserUtilitySurface, action: BrowserLayoutCommandAction) -> some View {
        BrowserSidebarLibraryButton(
            context: context.sidebar, flyout: context.libraryFlyout, surface: surface,
            carriesDownloads: context.plan.carriesNewFiles(slot.piece), form: form, action: action
        )
        .labelStyle(.iconOnly)
        .buttonStyle(
            CrestReachingButtonStyle(
                style: CrestChromeButtonStyle(
                    controlSize: plate, isSelected: action.isOn, pressReach: slot.pressReach())))
    }

    // MARK: - Actions - Outside a Piece

    /// The command, run from the menu as the button runs it.
    @ViewBuilder static func foldedItem(_ folded: BrowserLayoutFoldedPiece) -> some View {
        if let command = folded.part.command {
            let action = BrowserLayoutCommandAction(
                command: command, context: folded.context, commands: folded.commands)
            Button(action.title, systemImage: action.symbol, action: action.perform)
                .disabled(!action.isEnabled)
        }
    }
}
