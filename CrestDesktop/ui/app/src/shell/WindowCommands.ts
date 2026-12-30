import { type BrowserCommand, type CommandPageFacts, type Intent, PerformCommand } from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import { ShortcutKeys } from "../core/ShortcutKeys";
import { WindowPalette } from "../palette/WindowPalette.svelte";
import type { Session } from "../Session";
import type { WindowSettings } from "../settings/WindowSettings";
import { SpacePager } from "../spaces/SpacePager";
import type { RecentTabHold } from "../switcher/RecentTabHold.svelte";
import type { WindowClipboard } from "../WindowClipboard";
import type { HeldModifiers } from "./HeldModifiers.svelte";
import type { EdgeReveal } from "./Layout/EdgeReveal.svelte";
import { SidebarCommand } from "./Sidebar/SidebarCommand";
import type { WindowAppMenu } from "./WindowAppMenu.svelte";
import type { WindowCommandContext } from "./WindowCommandContext";
import type { WindowContents } from "./WindowContents.svelte";
import type { WindowPeek } from "./WindowPeek.svelte";

/**
 * Runs a window's commands, as the Mac's `BrowserCommandActions.perform`
 * does: a key, a palette row or a button sends the core one `PerformCommand`
 * with what the window shows, and the core decides whether the command runs,
 * commits what it changes and asks the window for what only the window can
 * do. The window keeps only what is its own and the core never sees: the
 * sidebar selection takes the keys it answers first, the held-key recent-tab
 * switcher takes its presses, and a command puts the palette away before it
 * runs. It says what stands in front of the tab, which Close closes first.
 */
export class WindowCommands {
    // #region Static Variables

    /** Each window's commands, by the session it is open over: each window is its own document. */
    private static readonly windows = new WeakMap<Session, WindowCommands>();

    // #endregion

    // #region Variables

    private readonly session: Session;
    public readonly context: WindowCommandContext;
    private readonly peek: WindowPeek;
    private readonly settings: WindowSettings;
    private readonly recentTabs: RecentTabHold;
    private readonly appMenu: WindowAppMenu;

    /** The window's command palette, which lists and runs these commands. */
    public readonly palette: WindowPalette;

    /** The strip along the window's top, which may hide with the window's buttons; none before the window draws its layout. */
    public topEdge: EdgeReveal | null = null;

    /** What the current page offers the core's command palette. */
    public get pageFacts(): CommandPageFacts | null {
        return this.context.current().pageFacts;
    }

    // #endregion

    // #region Constructors

    public constructor(
        session: Session,
        contents: WindowContents,
        context: WindowCommandContext,
        peek: WindowPeek,
        settings: WindowSettings,
        recentTabs: RecentTabHold,
        clipboard: WindowClipboard,
        modifiers: HeldModifiers,
        appMenu: WindowAppMenu,
    ) {
        this.session = session;
        this.appMenu = appMenu;
        this.context = context;
        this.peek = peek;
        this.settings = settings;
        this.recentTabs = recentTabs;
        this.palette = new WindowPalette(session, contents, settings, this, clipboard, modifiers);
        WindowCommands.windows.set(session, this);
    }

    // #endregion

    // #region Actions - Lookup

    /** The commands of the window open over `session`, once it has drawn. */
    public static of(session: Session): WindowCommands | undefined {
        return WindowCommands.windows.get(session);
    }

    // #endregion

    // #region Actions - Running

    /**
     * Runs `command`, pressed with `keys` when a key ran it. A slide a click
     * started asks for its Space as it lands; a command run before then asks
     * at once, and runs once the window shows that Space.
     */
    public run(command: BrowserCommand, keys: ShortcutKeys | null = null): void {
        const shows = SpacePager.shared.commitNow();
        if (shows) {
            void shows.then(() => this.perform(command, keys, false));
            return;
        }
        void this.perform(command, keys, false);
    }

    /** Runs a picked command through the same owner and reports the core's acceptance. */
    public runFromPalette(command: BrowserCommand): Promise<boolean> {
        return this.perform(command, null, true);
    }

    /** Shows the shown Space's Settings, as Ctrl+, does. */
    public openSettings(): void {
        this.palette.dismiss();
        this.settings.open();
    }

    /** Opens the window's application menu, or closes it while it shows, as Alt alone does. */
    public showAppMenu(): void {
        this.palette.dismiss();
        this.appMenu.toggleFromKeyboard();
    }

    /** Closes the Peek shown over the tab, as Esc does while one shows. */
    public closePeek(): void {
        this.peek.closeFromKeyboard();
    }

    private async perform(command: BrowserCommand, keys: ShortcutKeys | null, fromPalette: boolean): Promise<boolean> {
        if (!window.dispatchEvent(new SidebarCommand(command, this.selectionKey(command)))) return false;
        const wasHolding = this.recentTabs.isHolding;
        if (this.recentTabs.press(command, keys)) {
            this.palette.giveWay();
            if (!wasHolding) this.recentTabs.takeKeys();
            return false;
        }
        // The sidebar's picks may stand in front of the tab, so what closes them first waits to know them.
        if (command.closesFront && !(await this.context.settled())) return false;
        const context = !fromPalette && this.palette.isOpen ? this.context.behindPalette() : this.context.current();
        if (!fromPalette && !command.managesPalette) this.palette.dismiss();
        const pager = SpacePager.shared;
        const destination = command.spaceDirection ? pager.noteStep(command.spaceDirection) : null;
        if (destination) pager.lead(destination);
        const accepted = await this.send(PerformCommand({ command, context: { ...context, fromKeys: keys !== null } }));
        if (!accepted && destination) pager.abandon(destination);
        return accepted;
    }

    /** The keys `command` is bound to, which the sidebar selection answers before any command. */
    private selectionKey(
        command: BrowserCommand,
    ): { code: number; control: boolean; shift: boolean; alt: boolean } | null {
        const bound = this.session.core.state.shortcuts?.bindings.find((binding) => binding.command === command)?.keys;
        const keys = bound ? new ShortcutKeys(bound) : null;
        if (!keys || keys.code === null) return null;
        return { code: keys.code, control: keys.control, shift: keys.shift, alt: keys.alt };
    }

    private async send(intent: Intent): Promise<boolean> {
        try {
            await this.session.core.send(intent);
            return true;
        } catch (error: unknown) {
            if (!(error instanceof CoreRejection)) console.error(error);
            return false;
        }
    }

    // #endregion
}
