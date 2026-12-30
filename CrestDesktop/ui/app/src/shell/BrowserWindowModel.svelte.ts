import { untrack } from "svelte";

import type { ShortcutBinding } from "@crest/contracts";

import { Browsing } from "../core/Browsing";
import { Downloads } from "../Downloads.svelte";
import { ExtensionStore } from "../ExtensionStore";
import { SpaceBoardState } from "../library/SpaceBoard/SpaceBoardState.svelte";
import { LocalDocuments } from "../LocalDocuments";
import type { WindowPalette } from "../palette/WindowPalette.svelte";
import type { Session } from "../Session";
import { WindowSettings } from "../settings/WindowSettings";
import { SetupLauncher } from "../setup/SetupLauncher.svelte";
import { SpaceAccess } from "../spaces/SpaceAccess";
import { SpaceQuestions } from "../spaces/SpaceQuestions.svelte";
import { RecentTabHold } from "../switcher/RecentTabHold.svelte";
import type { TabPictures } from "../switcher/TabPictures";
import { ReleasePages } from "../updates/ReleasePages";
import { UtilityPresentation } from "../utilities/UtilityPresentation.svelte";
import { WindowClipboard } from "../WindowClipboard";
import { WindowNotices } from "../WindowNotices";
import { ClearUndo } from "./ClearUndo";
import { CoreMenuPresenter } from "./ContextMenu/CoreMenuPresenter";
import type { MenuLayer } from "./ContextMenu/MenuLayer.svelte";
import { WindowPageMenus } from "./ContextMenu/WindowPageMenus.svelte";
import { PageCosmetics } from "./ElementBlocking/PageCosmetics.svelte";
import { WindowExtensionPanels } from "./ExtensionActions/WindowExtensionPanels.svelte";
import { WindowExtensionPopups } from "./ExtensionActions/WindowExtensionPopups.svelte";
import { HeldModifiers } from "./HeldModifiers.svelte";
import { HostPages } from "./HostPages";
import { HostWindow } from "./HostWindow";
import { WindowInfoBars } from "./InfoBars/WindowInfoBars.svelte";
import { LayoutEditorState } from "./Layout/Editor/LayoutEditorState.svelte";
import { LayoutPieces } from "./Layout/LayoutPieces.svelte";
import { PageBarGlide } from "./Layout/PageBarGlide.svelte";
import { WindowEdges } from "./Layout/WindowEdges.svelte";
import { WindowLayout } from "./Layout/WindowLayout.svelte";
import { WindowLayoutFacts } from "./Layout/WindowLayoutFacts.svelte";
import { PageDocuments } from "./PageDocuments";
import { WindowProcessFailures } from "./PageFailure/WindowProcessFailures.svelte";
import { PageZoom } from "./PageZoom.svelte";
import { PopupWindowPresentation } from "./PopupWindowPresentation.svelte";
import { ProfilePlacements } from "./ProfilePlacements.svelte";
import { WindowPrompts } from "./prompts/WindowPrompts.svelte";
import { ProtectedMediaNotices } from "./ProtectedMediaNotices.svelte";
import { WindowQuestions } from "./questions/WindowQuestions.svelte";
import { WindowReaderMode } from "./ReaderMode/WindowReaderMode.svelte";
import { ArchivedPageSharing } from "./ScreenSharing/ArchivedPageSharing.svelte";
import { WindowShareSources } from "./ScreenSharing/WindowShareSources.svelte";
import { SidebarMenus } from "./Sidebar/SidebarMenus";
import { WindowSidebar } from "./Sidebar/WindowSidebar.svelte";
import { SiteControlsRequests } from "./SiteControl/SiteControlsRequests.svelte";
import type { CardHost } from "./SpaceCardModel.svelte";
import { WindowActionPerformer } from "./WindowActionPerformer.svelte";
import { WindowAppMenu } from "./WindowAppMenu.svelte";
import { WindowCardFocus } from "./WindowCardFocus";
import { WindowChromeLayout } from "./WindowChromeLayout.svelte";
import { WindowCommandContext } from "./WindowCommandContext";
import { WindowCommands } from "./WindowCommands";
import { WindowContents } from "./WindowContents.svelte";
import { WindowEditing } from "./WindowEditing";
import { WindowEngineReports } from "./WindowEngineReports.svelte";
import { WindowFindPages } from "./WindowFindPages.svelte";
import { WindowForwarding } from "./WindowForwarding";
import { WindowGuide } from "./WindowGuide";
import { WindowLayers } from "./WindowLayers";
import { WindowLinkHover } from "./WindowLinkHover.svelte";
import { WindowPagePictures } from "./WindowPagePictures.svelte";
import { WindowPagePlacement } from "./WindowPagePlacement.svelte";
import { WindowPeek } from "./WindowPeek.svelte";
import { WindowPictureInPicture } from "./WindowPictureInPicture.svelte";
import { WindowShortcuts } from "./WindowShortcuts.svelte";
import { WindowSpaceState } from "./WindowSpaceState.svelte";

// #region Types

/** The parent supplies the active window and its menu layer. */
export interface BrowserWindowSource {
    readonly session: Session;
    readonly menuLayer: MenuLayer;
}

// #endregion

/** Composes one desktop browser window and supplies the objects its cards share. */
export class BrowserWindowModel implements CardHost {
    // #region Static Variables

    /** Shared while the core has yet to publish shortcut bindings. */
    private static readonly noBindings: readonly ShortcutBinding[] = [];

    // #endregion

    // #region Variables

    /** The active window supplied by the parent. */
    private readonly source: BrowserWindowSource;

    /** What the window shows, whose entry count each card reads. */
    public readonly contents: WindowContents;

    /** The modifier keys held over the window. */
    public readonly modifiers: HeldModifiers;

    /** The Space manager over the window, which Show Spaces, Settings and Edit Space open. */
    public readonly spaceBoard: SpaceBoardState;

    /** The core's assigned shortcuts, once published. */
    public readonly currentBindings: readonly ShortcutBinding[] | undefined;

    /** Navigation of the page each address and tool strip shows. */
    public readonly browsing: Browsing;

    /** The window's downloads. */
    public readonly downloads: Downloads;

    /** Questions asked in this window. */
    public readonly windowQuestions: WindowQuestions;

    /** What the sidebar presents and how it moves. */
    public readonly windowSidebar: WindowSidebar;

    /** Utility lists opened by this window. */
    public readonly utilities: UtilityPresentation;

    /** The window's Peek and its page. */
    public readonly windowPeek: WindowPeek;

    /** The window's recent-tab switcher. */
    public readonly recentTabs: RecentTabHold;

    /** The window's pages whose engine couldn't create their view. */
    public readonly processFailures: WindowProcessFailures;

    /** The bars the engine raised over the window's pages. */
    public readonly infoBars: WindowInfoBars;
    public readonly extensionPanels: WindowExtensionPanels;
    public readonly shareSources: WindowShareSources;

    /** The find sessions owned by this window. */
    public readonly finds: WindowFindPages;

    /** The per-page link hover preview state owned by this window. */
    public readonly linkHover: WindowLinkHover;

    /** Questions about the Spaces the window shows. */
    public readonly spaceQuestions: SpaceQuestions;

    /** Commands shared by the cards, the keyboard, and the menus. */
    public readonly commands: WindowCommands;

    /** The command and address palette owned by the window. */
    public readonly palette: WindowPalette;

    /** Menus answered by the core for this window. */
    public readonly menus: CoreMenuPresenter;

    /** Menus whose anchor is in the sidebar. */
    public readonly sidebarMenus: SidebarMenus;

    /** The application menu Crest's mark at the top left opens. */
    public readonly appMenu: WindowAppMenu;

    /** The Spaces and cards drawn from the core window. */
    public readonly projection: WindowSpaceState;

    /** Pictures of tabs shown by the window. */
    public readonly pictures: TabPictures;
    public readonly pagePlacement: WindowPagePlacement;

    /** The window frame, sidebar placement and page geometry. */
    public readonly layout: WindowChromeLayout;

    /** The window's chrome as the core places this device's layout in it. */
    public readonly windowLayout: WindowLayout;

    /** What the pieces of the window's layout read and act through. */
    public readonly pieces: LayoutPieces;

    /** The layout editor over the window, which Customize Layout opens. */
    public readonly layoutEditor = new LayoutEditorState();

    /** The bars along the window\'s top and bottom, which may hide off their edges. */
    public readonly edges: WindowEdges;

    /** The layer this window supplied to its cards and menu presenters at opening. */
    public readonly menuLayer: MenuLayer;

    /** Keyboard and pointer focus between the cards and address field. */
    public readonly focus: WindowCardFocus;

    /** Visibility shared between the window overlays. */
    public readonly layers: WindowLayers;

    /** The window and workspace the parent currently supplies. */
    public get session(): Session {
        return this.source.session;
    }

    /** Tabs whose pages their cards have asked to open. */
    public get opening(): CardHost["opening"] {
        return this.projection.opening;
    }

    /** Whether a newly entered Space is opening its Start Page. */
    public get entering(): CardHost["entering"] {
        return this.projection.enteringSpace;
    }

    /** Whether a tab is taking a Peek’s page. */
    public get adopting(): CardHost["adopting"] {
        return this.windowPeek.adopting;
    }

    /** The number of completed Space entries. */
    public get entries(): number {
        return this.contents.entryCount;
    }

    /** Shortcut labels available to the palette and cards. */
    public get bindings(): readonly ShortcutBinding[] {
        return this.currentBindings ?? BrowserWindowModel.noBindings;
    }

    /** Whether the palette covers the cards. */
    public get obscured(): boolean {
        return this.palette.isOpen;
    }

    /** Whether anything but a Peek, which previews its own links, stands over the pages. */
    public get overlaid(): boolean {
        return Boolean(
            this.palette.isOpen ||
            this.layoutEditor.isPresented ||
            this.recentTabs.held ||
            this.windowSidebar.dialog ||
            this.menus.showsMenu ||
            this.windowQuestions.current,
        );
    }

    /** Whether the workspace is private. */
    public get isPrivate(): boolean {
        return this.projection.isPrivate;
    }

    /** Where the palette hands focus back on the Start Page. */
    public get startPageFocus(): CardHost["startPageFocus"] {
        return this.palette.startPageFocus;
    }

    /** The live page surfaces owned by the shown cards. */
    public get livePageIds(): ReadonlySet<string> {
        return this.projection.livePageIds;
    }

    /** The workspace’s Spaces in pager order. */
    public get spaces(): CardHost["spaces"] {
        return this.projection.spaces;
    }

    /** Downloads from the core read model, which drive the flights. */
    public get liveDownloads(): Session["core"]["state"]["downloads"] {
        return this.session.state.downloads;
    }

    // #endregion

    // #region Constructors

    /** Opens the window parts in the order their contexts and commands need them. */
    public constructor(source: BrowserWindowSource) {
        this.source = source;
        this.browsing = $derived(new Browsing(this.session));
        const opened = untrack(() => source.session);
        const downloads = new Downloads(opened);
        const contents = new WindowContents(opened);
        const clipboard = new WindowClipboard(opened.shell);
        const clearUndo = new ClearUndo(opened);
        const modifiers = new HeldModifiers();
        const windowQuestions = new WindowQuestions(opened);
        const windowSidebar = new WindowSidebar(opened, contents, modifiers, windowQuestions);
        const utilities = new UtilityPresentation(opened);
        const windowSettings = new WindowSettings(opened, contents);
        this.spaceBoard = new SpaceBoardState(opened);
        $effect(() => {
            const shell = this.session.shell;
            if (!shell) return;
            shell.onReplaceEngineAutofillPage = (page, empty) =>
                void windowSettings.replaceEngineAutofillPage(page, empty);
            return () => {
                shell.onReplaceEngineAutofillPage = undefined;
            };
        });
        const windowPeek = new WindowPeek(opened, contents);
        windowSidebar.tabCover = windowPeek;
        const recentTabs = new RecentTabHold(opened);
        const pageFinds = new WindowFindPages(opened);
        const spaceQuestions = new SpaceQuestions(opened, windowQuestions);
        const processFailures = new WindowProcessFailures(opened);
        const projection = new WindowSpaceState(source, opened, contents, spaceQuestions, processFailures);
        this.pagePlacement = new WindowPagePlacement(projection);
        new WindowPictureInPicture(projection);
        $effect(() => WindowForwarding.follow(opened));
        // What says a file finished goes once the window leaves the file's Space, or that Space locks.
        const namedProfileId = $derived.by(() => {
            const profileId = projection.space?.profileId;
            return profileId && !downloads.isLocked(profileId) ? profileId : null;
        });
        $effect(() => {
            const profileId = namedProfileId;
            return () => {
                if (profileId) WindowNotices.shared.dismiss(profileId);
            };
        });
        const pageZoom = new PageZoom(opened, {
            get livePageIds() {
                const pageId = windowPeek.commandPageId;
                return pageId ? new Set([...projection.livePageIds, pageId]) : projection.livePageIds;
            },
        });
        const reader = new WindowReaderMode(opened, projection);
        new WindowPrompts(
            opened,
            windowQuestions,
            downloads,
            (pageId) => projection.livePageIds.has(pageId) || windowPeek.commandPageId === pageId,
        );
        const extensionPopups = new WindowExtensionPopups(opened, {
            get space() {
                return contents.space;
            },
            get pageId() {
                return windowPeek.commandPageId ?? contents.page?.id ?? null;
            },
        });
        this.extensionPanels = new WindowExtensionPanels(opened, contents);
        const commandContext = new WindowCommandContext(
            opened,
            contents,
            windowPeek,
            windowSidebar,
            utilities,
            pageFinds,
            pageZoom,
            reader,
            extensionPopups,
            this.layoutEditor,
            () => layout,
        );
        const windowMenus = new CoreMenuPresenter(
            opened,
            commandContext,
            untrack(() => source.menuLayer),
        );
        const editing = new WindowEditing(opened.shell, commandContext);
        const appMenu = new WindowAppMenu(opened, windowMenus, commandContext, editing);
        const commands = new WindowCommands(
            opened,
            contents,
            commandContext,
            windowPeek,
            windowSettings,
            recentTabs,
            clipboard,
            modifiers,
            appMenu,
        );
        const palette = commands.palette;
        new WindowPageMenus(opened, windowMenus, clipboard);
        const sidebarMenus = new SidebarMenus(opened, windowSidebar, windowMenus);
        new WindowShortcuts(
            opened,
            commands,
            palette,
            windowPeek,
            recentTabs,
            untrack(() => source.menuLayer),
        );
        const infoBars = new WindowInfoBars(opened);
        this.shareSources = new WindowShareSources(opened);
        new ArchivedPageSharing(opened);
        new ProfilePlacements(opened, projection);
        // A window a page here asks for, such as a sign-in popup, opens as a
        // Quick Window over this one; a Quick Window presents its own page's.
        new PopupWindowPresentation(opened);
        const cosmetics = new PageCosmetics(opened, projection);
        const pages = new HostPages(opened, pageFinds);
        $effect(() => opened.state.subscribe((batch) => pages.observe(batch)));
        const layout = new WindowChromeLayout(opened, projection, windowSidebar);
        new WindowActionPerformer(opened, {
            window: new HostWindow(opened),
            contents,
            pages,
            documents: new PageDocuments(opened),
            zoom: pageZoom,
            sidebar: windowSidebar,
            palette,
            utilities,
            settings: windowSettings,
            setup: SetupLauncher.shared,
            spaces: spaceQuestions,
            peek: windowPeek,
            downloads,
            extensions: ExtensionStore.shared,
            extensionPanels: this.extensionPanels,
            extensionPopups,
            clipboard,
            clearUndo,
            files: new LocalDocuments(opened),
            siteControls: SiteControlsRequests.of(opened),
            cosmetics,
            reader,
            editing,
            guide: new WindowGuide(opened, contents),
            layoutEditor: this.layoutEditor,
            layout,
        });
        if (opened.shell && opened.role.savesWindow) void new ReleasePages(opened).showDue();
        const { pictures } = new WindowPagePictures(projection);
        this.currentBindings = $derived(this.session.state.shortcuts?.bindings);

        const windowLayout = new WindowLayout(opened, new WindowLayoutFacts(opened, projection, layout));
        $effect(() => {
            const { hidesSidebar } = windowLayout;
            if (hidesSidebar !== null) untrack(() => layout.followSidebar(hidesSidebar));
        });
        const model = this;
        const linkHover = new WindowLinkHover({
            get shownSpaceId() {
                return projection.space?.id ?? null;
            },
            get shownTabId() {
                return projection.shownTabId;
            },
            get overlayActive() {
                return model.overlaid;
            },
        });
        new WindowEngineReports(projection, pageFinds, linkHover, windowPeek, pictures, [
            processFailures,
            infoBars,
            this.extensionPanels,
            reader,
            this.shareSources,
        ]);
        new ProtectedMediaNotices(opened, projection, windowPeek);

        this.downloads = downloads;
        this.contents = contents;
        this.modifiers = modifiers;
        this.windowQuestions = windowQuestions;
        this.windowSidebar = windowSidebar;
        this.utilities = utilities;
        this.windowPeek = windowPeek;
        this.recentTabs = recentTabs;
        this.spaceQuestions = spaceQuestions;
        this.commands = commands;
        this.palette = palette;
        this.sidebarMenus = sidebarMenus;
        this.appMenu = appMenu;
        this.projection = projection;
        this.pictures = pictures;
        this.layout = layout;
        this.windowLayout = windowLayout;
        this.menuLayer = untrack(() => source.menuLayer);
        this.finds = pageFinds;
        this.linkHover = linkHover;
        this.processFailures = processFailures;
        this.infoBars = infoBars;
        this.menus = windowMenus;
        this.focus = new WindowCardFocus(projection, palette);
        this.layers = new WindowLayers(
            projection,
            layout,
            windowSidebar,
            windowQuestions,
            palette,
            recentTabs,
            pictures,
        );
        this.pieces = new LayoutPieces({
            session: opened,
            browsing: untrack(() => this.browsing),
            projection,
            layout: windowLayout,
            chrome: layout,
            commands,
            appMenu,
            menus: windowMenus,
            utilities,
            sidebar: windowSidebar,
            sidebarMenus,
            layers: this.layers,
            downloads,
        });
        this.edges = new WindowEdges({
            session: opened,
            layout: windowLayout,
            projection,
            palette,
            appMenu,
            menuLayer: this.menuLayer,
            layoutEditor: this.layoutEditor,
        });
        commands.topEdge = this.edges.top;
        appMenu.bringOut = (button) => this.edges.top.bringOut(button);
        new PageBarGlide({
            get root() {
                return layout.windowRoot;
            },
            get top() {
                return windowLayout.titleBarHeight;
            },
        });
    }

    // #endregion

    // #region Actions - Keyboard

    /**
     * Leaves page fullscreen before the window handles Escape for another
     * surface; then a verification under way, the layout editor, and what the Space
     * manager opened last, unless a menu or a question has the keys.
     */
    public captureKey(event: KeyboardEvent): void {
        if (this.layout.fullscreen.exitOnEscape(event)) return;
        SpaceAccess.shared.verificationKey(this.session, event);
        if (event.defaultPrevented) return;
        const isCovered = this.menus.showsMenu || this.windowQuestions.current !== null;
        this.layoutEditor.captureKey(event, isCovered);
        if (event.defaultPrevented) return;
        this.spaceBoard.escape(event, isCovered);
    }

    // #endregion
}
