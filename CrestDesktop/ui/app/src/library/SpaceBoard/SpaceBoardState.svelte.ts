import { tick, untrack } from "svelte";

import { PresentSpaceManager, SettingsDestination, SettingsSpaceTab } from "@crest/contracts";

import { SpecialKey } from "../../core/SpecialKey";
import type { Session } from "../../Session";
import { SettingsRequests } from "../../settings/SettingsRequests.svelte";
import type { SettingsTabState } from "../../settings/SettingsTabMemory";
import { WindowSettings } from "../../settings/WindowSettings";
import type { WindowSidebar } from "../../shell/Sidebar/WindowSidebar.svelte";
import { SurfaceFocus } from "../../shell/SurfaceFocus";
import type { SpaceBoardDrag } from "./SpaceBoardDrag.svelte";
import { SpaceBoardPace } from "./SpaceBoardPace";

/**
 * How the Space manager stands over a window, as the Mac's
 * `BrowserSpaceManagerState` and the presenting half of its
 * `BrowserSpaceManager`: it opens and closes as the core's window says
 * (`showsSpaceManager`), crossfading the window into its board and back, and
 * keeps the Space whose settings stand beside its card, with the Settings
 * place that page reads, kept from one Space to the next as a Settings tab
 * keeps it. The window's model owns it, so the window's own view recedes
 * under the board, and Settings, the window's actions and the Library open
 * it through `of`.
 */
export class SpaceBoardState {
    // #region Static Variables

    /** Each window's Space manager, by the session it is open over: each window is its own document. */
    private static readonly windows = new WeakMap<Session, SpaceBoardState>();

    // #endregion

    // #region Variables

    private readonly session: Session;

    /** The crossfade's end, waiting to finish covering or dismissing. */
    private settle: ReturnType<typeof setTimeout> | null = null;

    /** Whether the Space manager stands over the window, from the moment it starts to come in until it has gone. */
    public isPresented = $state(false);

    /** Whether the Space manager covers the window, which its crossfade moves toward as it comes and goes. */
    public covers = $state(false);

    /** Whether the window's own view is out of sight under the Space manager, once the crossfade has covered it. */
    public hidesWindow = $state(false);

    /**
     * Whether the cards show: from the moment the Space manager starts to come
     * in, already there, until it starts to go, when they fade with the
     * crossfade.
     */
    public showsBoard = $state(false);

    /**
     * Whether the board was built, which it stays from its first opening on,
     * out of sight, layout and reach while the Space manager is closed, so it
     * opens without building every card again.
     */
    public keepsBoard = $state(false);

    /** The Space whose settings show beside its card, or null while every card lies on the board. */
    public editedSpaceId = $state<string | null>(null);

    /** Whether the bar's options flyout is open. */
    public showsOptions = $state(false);

    /** The board's element while it is built, whose style is settled before its crossfade starts. */
    public element: HTMLElement | null = null;

    /** The board's own sidebar while it is built, which renames a card's rows while the Space manager shows. */
    public sidebar: WindowSidebar | null = null;

    /** What carries the board's cards while it is built, whose Escape puts a carried card back. */
    public drag: SpaceBoardDrag | null = null;

    /** What the Space's page of Settings beside its card reads: the Space and tab it shows, and its scrolls. */
    public readonly settings: SettingsTabState = {
        selection: { kind: "page", destination: SettingsDestination.general },
        spaceTab: SettingsSpaceTab.appearance,
        taken: 0,
        scrolls: new Map(),
    };

    /** The id the Space's page of Settings beside a card goes by, which no Settings tab has. */
    public get settingsId(): string {
        return `space-board:${this.session.windowId}`;
    }

    /** Whether the core's window shows the Space manager. */
    private readonly shows = $derived.by(
        () => this.session.state.windows.get(this.session.windowId)?.showsSpaceManager ?? false,
    );

    /** How fast the Space manager comes and goes, as the person chose in the options. */
    public get pace(): SpaceBoardPace {
        return SpaceBoardPace.chosen(this.session.appearance.current.spaceManagerOpenLength);
    }

    // #endregion

    // #region Constructors

    /** The Space manager of the window open over `session`, following the core's window as it opens and closes it. */
    public constructor(session: Session) {
        this.session = session;
        SpaceBoardState.windows.set(session, this);
        $effect(() => {
            const shows = this.shows;
            untrack(() => (shows ? this.open() : this.dismiss()));
        });
        $effect(() => () => this.stopSettling());
    }

    // #endregion

    // #region Actions - Lookup

    /** The Space manager of the window open over `session`, once it has drawn. */
    public static of(session: Session): SpaceBoardState | undefined {
        return SpaceBoardState.windows.get(session);
    }

    // #endregion

    // #region Actions - Asking

    /** Asks the core to show the Space manager, as Show Spaces, Settings' Spaces row and the Library's tile do. */
    public present(): void {
        this.send(true);
    }

    /** Asks the core to close the Space manager, as Done does. */
    public done(): void {
        this.send(false);
    }

    /** Closes the Space settings beside a card, or else the Space manager, as Escape does. */
    public close(): void {
        if (this.editedSpaceId !== null) {
            this.stopEditing();
            return;
        }
        this.done();
    }

    /**
     * Takes Escape while the Space manager shows, as the Mac's keys do,
     * closing what it opened last: a field that has the keys, a popover such
     * as the options or a color's, a carried card, a menu or a question
     * (`busy`) keeps its own, and so does a sheet over a Space's settings,
     * which closes alone as a Mac sheet does: a modal dialog, or a sheet such
     * as Artwork Credits that holds the keys.
     */
    public escape(event: KeyboardEvent, busy: boolean): void {
        if (!this.isPresented || busy || this.drag?.isCarrying || event.isComposing) return;
        if (SpecialKey.pressedBy(event) !== SpecialKey.escape) return;
        if (SurfaceFocus.isOpen) return;
        if (document.querySelector("dialog:modal")) return;
        const target = event.target;
        if (target instanceof HTMLElement && target.closest("[aria-modal='true']")) return;
        if (target instanceof HTMLElement && (target.isContentEditable || target.matches("input, textarea, select")))
            return;
        event.preventDefault();
        event.stopPropagation();
        this.close();
    }

    private send(shows: boolean): void {
        const { windowId } = this.session;
        void this.session.core.send(PresentSpaceManager({ windowId, shows })).catch(() => undefined);
    }

    // #endregion

    // #region Actions - Editing

    /**
     * Shows the Space's settings beside its card, on `tab` or the tab last
     * shown: a page already there is asked to move to it, and a page to come
     * starts there.
     */
    public edit(spaceId: string, tab: SettingsSpaceTab = this.settings.spaceTab): void {
        if (this.editedSpaceId === null) {
            this.settings.selection = { kind: "space", spaceId };
            this.settings.spaceTab = tab;
        }
        SettingsRequests.shared.request(this.settingsId, { kind: "space", spaceId, tab: tab.name });
        this.editedSpaceId = spaceId;
    }

    /** Shows a new Space's settings beside its card with its name ready to type, as a new Space opens. */
    public editNew(spaceId: string, tab?: SettingsSpaceTab): void {
        WindowSettings.of(this.session)?.rename.request(spaceId);
        this.edit(spaceId, tab);
    }

    /** Lays the edited Space's card back among the others. */
    public stopEditing(): void {
        this.editedSpaceId = null;
    }

    // #endregion

    // #region Actions - Presenting

    /**
     * Crossfades the window into the Space manager, as its cards slide in: it
     * stands clear over the window for a frame first, so it has somewhere to
     * fade in from, its board measured and its cards stacked past its edge.
     */
    private open(): void {
        if (this.isPresented && this.covers) return;
        this.stopSettling();
        this.keepsBoard = true;
        this.isPresented = true;
        this.showsBoard = true;
        void tick().then(() => requestAnimationFrame(() => requestAnimationFrame(() => this.cover())));
    }

    /** Moves the crossfade toward covering the window, once the board stood clear over it for a frame. */
    private cover(): void {
        if (!this.shows || !this.isPresented) return;
        // The board's resting style is in before the crossfade moves it.
        void this.element?.getBoundingClientRect();
        this.covers = true;
        this.settleAfter(() => {
            if (this.covers) this.hidesWindow = true;
        });
    }

    /** Crossfades the Space manager back into the window. */
    private dismiss(): void {
        if (!this.isPresented) return;
        this.stopSettling();
        this.hidesWindow = false;
        this.covers = false;
        this.showsBoard = false;
        this.showsOptions = false;
        this.settleAfter(() => {
            if (this.covers) return;
            this.isPresented = false;
            this.stopEditing();
        });
    }

    /** Runs `finish` once the crossfade has run its length, or at once where the pace has none. */
    private settleAfter(finish: () => void): void {
        const crossfade = this.pace.crossfade;
        if (!crossfade) {
            finish();
            return;
        }
        this.settle = setTimeout(() => {
            this.settle = null;
            finish();
        }, SpaceBoardPace.length(crossfade));
    }

    private stopSettling(): void {
        if (this.settle !== null) clearTimeout(this.settle);
        this.settle = null;
    }

    // #endregion
}
