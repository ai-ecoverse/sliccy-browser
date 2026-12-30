import { flushSync, untrack } from "svelte";

import {
    type BrowserCommand,
    type CommandPageFacts,
    type PaletteNativeOpenMove,
    type PaletteOrigin,
    PaletteSource,
    type PaletteSpaceMove,
    PaletteSurface,
    type SettingsDestination,
    type ShortcutModifiers,
    TabSurface,
} from "@crest/contracts";

import type { Session } from "../Session";
import { SettingsRequests } from "../settings/SettingsRequests.svelte";
import type { WindowSettings } from "../settings/WindowSettings";
import type { HeldModifiers } from "../shell/HeldModifiers.svelte";
import { HostWindow } from "../shell/HostWindow";
import { WindowQuestions } from "../shell/questions/WindowQuestions.svelte";
import { ShownPage } from "../shell/ShownPage";
import type { WindowCommands } from "../shell/WindowCommands";
import type { WindowContents } from "../shell/WindowContents.svelte";
import { SpaceAccess } from "../spaces/SpaceAccess";
import { SpacePager } from "../spaces/SpacePager";
import type { WindowClipboard } from "../WindowClipboard";
import { type PaletteHost, PaletteInteraction } from "./PaletteInteraction.svelte";
import { PaletteMorph } from "./PaletteMorph.svelte";
import { PaletteSpaceHandoff } from "./PaletteSpaceHandoff";

// #region Types

/** A request for a Start Page's palette to start over, for the tab it names. */
export interface StartPageFocus {
    readonly tabId: string | null;
    readonly count: number;
}

// #endregion

/**
 * A window's command palette, as the Mac's: New Tab opens it with nothing
 * typed, Open Location with the shown tab's address. New Tab's keys put it away
 * again, and Open Location's select the whole address again. On a Start Page,
 * New Tab gives the page's own palette the keyboard instead. A palette speaks for the Space and tab the window showed
 * when it opened, so another Space or tab puts it away. It is the host of
 * the palette it shows: the commands it lists and runs are the window's.
 */
export class WindowPalette implements PaletteHost {
    // #region Static Variables

    /** Where a press on a page, or on what stands over it, leaves the keyboard. */
    private static readonly pageArea = ".page-card, .peek-card";

    // #endregion

    // #region Variables

    /** The window session whose palette this owns. */
    public readonly session: Session;
    private readonly contents: WindowContents;
    private readonly settings: WindowSettings;
    private readonly windowCommands: WindowCommands;
    private readonly clipboard: WindowClipboard;
    private readonly modifiers: HeldModifiers;
    private readonly window: HostWindow;
    private opensNewTab: boolean;
    private startPageTabId: string | null = null;

    /** The handoff shared by the overlay and its address fields. */
    public readonly morph: PaletteMorph;

    /** The palette over the window, or null while none shows. */
    public model = $state.raw<PaletteInteraction | null>(null);

    /** A request for the Start Page's own palette to start over, for the tab it names. */
    private returnFocus: HTMLElement | null = null;

    public startPageFocus = $state.raw<StartPageFocus>({ tabId: null, count: 0 });

    /** Whether a palette shows over the window. */
    public get isOpen(): boolean {
        return this.model !== null;
    }

    /** Whether the open palette stands at the address field of a bar. */
    public get standsAtField(): boolean {
        return this.model !== null && this.morph.standsAtField(this.model.origin.surface);
    }

    /** The exact opening mask supplied by the window's held keys. */
    public get held(): ShortcutModifiers {
        return this.modifiers.mask;
    }

    public get pageFacts(): CommandPageFacts | null {
        return this.windowCommands.pageFacts;
    }

    /** Whether the shown Space is locked, whose address stays its own. */
    private readonly isLocked = $derived.by(() => {
        const { space } = this.contents;
        return (this.session.coreVersion, !!space && SpaceAccess.shared.isLocked(this.session.core, space));
    });

    // #endregion

    // #region Constructors

    /** Binds the existing window services used by palette moves. */
    public constructor(
        session: Session,
        contents: WindowContents,
        settings: WindowSettings,
        commands: WindowCommands,
        clipboard: WindowClipboard,
        modifiers: HeldModifiers,
    ) {
        this.session = session;
        this.contents = contents;
        this.settings = settings;
        this.windowCommands = commands;
        this.clipboard = clipboard;
        this.modifiers = modifiers;
        this.window = new HostWindow(session);
        this.opensNewTab = false;
        this.morph = new PaletteMorph(session.appearance);
        $effect(() => this.dismissWhenMoved());
        $effect(() => this.dismissWhenLocked());
        $effect.pre(() => this.promoteStartPage());
    }

    // #endregion

    // #region Actions - Opening

    /** Opens the palette for a new tab, or puts away one open for a new tab, as New Tab does. */
    public toggleNewTab(): void {
        if (this.startPageTakesNewTab()) return;
        if (this.model && this.opensNewTab) {
            this.dismiss();
            return;
        }
        this.openNewTab();
    }

    /** Opens the palette on `address`, or selects everything in one already open on a location, as Open Location does. */
    public editLocation(address: string | null): void {
        if (this.model && !this.opensNewTab && !this.morph.edit?.closing) this.model.selectForEditing();
        else this.openLocation(address);
    }

    /** Opens the palette with nothing typed, or gives a Start Page's own palette the keyboard. */
    public openNewTab(): void {
        if (this.startPageTakesNewTab()) return;
        this.open(true, "");
    }

    /** Opens the palette on the given address or that of the shown tab, or with nothing typed while the Space is locked. */
    public openLocation(address: string | null): void {
        const shown = address ?? this.contents.tab?.url ?? this.contents.page?.live.url ?? "";
        this.open(false, this.isLocked ? "" : shown);
    }

    /** Whether `active` gets the keyboard back: not a button that has it only from being pressed, as the address. */
    private static keepsKeyboard(active: Element | null): active is HTMLElement {
        return (
            active instanceof HTMLElement && !(active instanceof HTMLButtonElement && !active.matches(":focus-visible"))
        );
    }

    /** A question already up is answered first, as a sheet holds the Mac's window. */
    private open(opensNewTab: boolean, text: string): void {
        const space = this.contents.space;
        if (!space || WindowQuestions.of(this.session)?.current) return;
        const active = document.activeElement;
        if (!this.model) this.returnFocus = WindowPalette.keepsKeyboard(active) ? active : null;
        this.morph.cancelEdit();
        this.model?.close();
        this.opensNewTab = opensNewTab;
        this.model = new PaletteInteraction(
            this,
            {
                windowId: this.session.windowId,
                spaceId: space.id,
                tabId: this.contents.tabId,
                pageId: null,
                surface: opensNewTab ? PaletteSurface.newTab : PaletteSurface.location,
            },
            text,
            true,
        );
        if (!opensNewTab && this.standsAtField && !this.isLocked && this.contents.tab?.surface !== TabSurface.startPage)
            this.morph.editLocation(this.model);
        this.offerPasteboard(this.model);
    }

    /**
     * Gives `model` the clipboard's text where the person has Paste and Go on,
     * as the Mac's palette reads the pasteboard as it opens; with it off, the
     * clipboard isn't read.
     */
    private offerPasteboard(model: PaletteInteraction): void {
        const { shell, state, workspaceId } = this.session;
        const sources = state.workspaces.get(workspaceId)?.appPreferences.palette.sources ?? [];
        const offers = sources.some((entry) => entry.source === PaletteSource.pasteAndGo && entry.isEnabled);
        if (!shell || !offers) return;
        void shell
            .readClipboardText()
            .catch(() => null)
            .then((text) => model.offerPasteboard(text));
    }

    /** Prepares a card's resting field while the pager keeps the card mounted. */
    public forCard(spaceId: string, tabId: string, standIn: boolean): PaletteInteraction {
        const origin: PaletteOrigin = {
            windowId: this.session.windowId,
            spaceId,
            tabId,
            pageId: null,
            surface: standIn ? PaletteSurface.preview : PaletteSurface.embedded,
        };
        return new PaletteInteraction(this, origin, "", !standIn);
    }

    private promoteStartPage(): void {
        const tab = this.contents.tab;
        if (tab?.surface === TabSurface.webPage && tab.id === this.startPageTabId)
            void this.morph.promoteStartPage(tab.id);
        this.startPageTabId = tab?.surface === TabSurface.startPage ? tab.id : null;
    }

    /** On a Start Page, New Tab puts the overlay away and gives the page's own palette the keyboard, starting over. */
    private startPageTakesNewTab(): boolean {
        const tab = this.contents.tab;
        if (tab?.surface !== TabSurface.startPage) return false;
        this.dismiss();
        this.startPageFocus = { tabId: tab.id, count: this.startPageFocus.count + 1 };
        return true;
    }

    // #endregion

    // #region Actions - Host

    /** Returns to the invoking control when the palette closes over the same page. */
    public dismiss(): void {
        const model = this.model;
        const previous = this.returnFocus;
        if (!this.putAway() || !model) return;
        requestAnimationFrame(() => {
            // A press on the page, or on what stands over it, already gave the keyboard there.
            if (this.model || document.activeElement?.closest(WindowPalette.pageArea)) return;
            const restorable =
                this.showsOrigin(model.origin) &&
                previous?.isConnected &&
                previous !== document.body &&
                !previous.closest("[inert]");
            if (restorable) previous.focus({ preventScroll: true });
            if (!restorable || document.activeElement !== previous) ShownPage.focus();
        });
    }

    /** Puts the palette away for what takes the keyboard next, as the recent-tab switcher does. */
    public giveWay(): void {
        // The palette holds the keyboard until it is drawn as gone.
        if (this.putAway()) flushSync();
    }

    private putAway(): boolean {
        if (!this.model) return false;
        this.morph.endEdit();
        this.model.close();
        this.model = null;
        this.returnFocus = null;
        return true;
    }

    /** Puts an overlay model away, leaving the Start Page's own field in place. */
    public dismissModel(model: PaletteInteraction): void {
        if (this.model === model) this.dismiss();
    }

    /** Checks the source of a reply against the window and its prepared cards. */
    public hasOrigin(model: PaletteInteraction): boolean {
        const origin = model.origin;
        const state = this.session.core.state;
        if (origin.surface === PaletteSurface.preview) {
            const window = state.windows.get(origin.windowId);
            return window?.shownTabs.find((tab) => tab.spaceId === origin.spaceId)?.tabId === origin.tabId;
        }
        if (origin.surface === PaletteSurface.embedded) {
            const space = state.workspaces.get(this.session.workspaceId)?.spaces.get(origin.spaceId);
            return space?.tabs.some((tab) => tab.id === origin.tabId && tab.surface === TabSurface.startPage) ?? false;
        }
        return this.model === model && this.showsOrigin(origin);
    }

    /** Checks the window still shows the origin that will perform a move. */
    public canAct(model: PaletteInteraction): boolean {
        if (model.origin.surface === PaletteSurface.embedded) {
            return !this.model && this.showsOrigin(model.origin) && this.hasOrigin(model);
        }
        return this.model === model && this.showsOrigin(model.origin);
    }

    private showsOrigin(origin: PaletteOrigin): boolean {
        return (
            origin.spaceId === this.contents.space?.id &&
            origin.tabId === this.contents.tabId &&
            (!origin.pageId || origin.pageId === this.contents.page?.id)
        );
    }

    /** Runs a picked command and returns the window's acceptance. */
    public runCommand(command: BrowserCommand): Promise<boolean> {
        return this.windowCommands.runFromPalette(command);
    }

    /** Copies a literal through the window's clipboard. */
    public copy(text: string): void {
        this.clipboard.copyText(text);
    }

    /** Requests the named page and reports whether the Settings presenter accepted it. */
    public openSettings(destination: SettingsDestination): boolean {
        const previous = SettingsRequests.shared.current;
        this.settings.openPage(destination);
        return SettingsRequests.shared.current !== previous;
    }

    /** Commits a Space selection once at the pager handoff. */
    public async showSpace(move: PaletteSpaceMove): Promise<boolean> {
        const handoff = new PaletteSpaceHandoff(this.session.core, move);
        if (!SpacePager.shared.lead(move.spaceId, true, handoff)) handoff.commit();
        return handoff.accepted;
    }

    /**
     * Opens the address in a Quick Window over this window, in the palette's
     * Space, the browser palette's one native opening, as the Mac's ⌥Return.
     */
    public openNatively(move: PaletteNativeOpenMove): Promise<boolean> {
        return this.window.openQuick(move.origin.spaceId, move.address);
    }

    /** A Space that locks puts away the palette open on its address. */
    private dismissWhenLocked(): void {
        const locked = this.isLocked;
        untrack(() => {
            if (!locked || this.opensNewTab) return;
            this.morph.cancelEdit();
            this.dismiss();
        });
    }

    /** Another Space or tab puts the overlay away. */
    private dismissWhenMoved(): void {
        const spaceId = this.contents.space?.id;
        const tabId = this.contents.tabId;
        const pageId = this.contents.page?.id;
        untrack(() => {
            const origin = this.model?.origin;
            if (
                !origin ||
                origin.spaceId !== spaceId ||
                origin.tabId !== tabId ||
                (origin.pageId && origin.pageId !== pageId)
            ) {
                this.morph.cancelEdit();
                this.dismiss();
            }
        });
    }

    // #endregion
}
