import { untrack } from "svelte";

import { BrowserCommand, type ShortcutBinding, TaskbarCommands } from "@crest/contracts";
import type { ShellShortcut } from "@crest/core-client";

import { KeyCapture } from "../core/KeyCapture.svelte";
import { ShortcutKeys } from "../core/ShortcutKeys";
import type { WindowPalette } from "../palette/WindowPalette.svelte";
import type { Session } from "../Session";
import type { RecentTabHold } from "../switcher/RecentTabHold.svelte";
import { WindowNotices } from "../WindowNotices";
import type { MenuLayer } from "./ContextMenu/MenuLayer.svelte";
import { InterfaceShortcut } from "./InterfaceShortcut";
import type { WindowQuestions } from "./questions/WindowQuestions.svelte";
import type { WindowShareSources } from "./ScreenSharing/WindowShareSources.svelte";
import type { WindowCommands } from "./WindowCommands";
import type { WindowPeek } from "./WindowPeek.svelte";

/**
 * Runs a window's commands from their keys. Inside Crest the shell offers
 * every key to the window's bindings before a page or the interface's own
 * fields see it, and again when they let it go, and says which command to
 * run; in a development browser no shell is there, so the window listens
 * itself. The window binds every command the device offers keys for, with
 * who answers the keys while a page or a field uses them too, and the keys
 * it answers itself. While the recent-tab switcher is held, or a field
 * records keys, it binds none: the switcher or the field hears every key.
 */
export class WindowShortcuts {
    // #region Static Variables

    /** The notice that says how to run a command whose keys a page kept. */
    private static readonly pressAgainKey = "press-again";

    /** The input types that take no typing. */
    private static readonly untypedInputs: ReadonlySet<string> = new Set([
        "button",
        "checkbox",
        "color",
        "file",
        "image",
        "radio",
        "range",
        "reset",
        "submit",
    ]);

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly commands: WindowCommands;
    private readonly palette: WindowPalette;
    private readonly peek: WindowPeek;
    private readonly recentTabs: RecentTabHold;
    private readonly menuLayer: MenuLayer;
    private readonly questions: WindowQuestions;
    private readonly shareSources: WindowShareSources;
    private table: readonly ShellShortcut[] = [];
    private sent = "";

    /** The keys each command the device offers answers to, in catalog order. */
    private readonly bindings: readonly ShortcutBinding[];
    private readonly unavailable: readonly BrowserCommand[] | undefined;

    /** Whether something over the window has its keys: a Peek, the palette or a menu. */
    private get isCovered(): boolean {
        return this.peek.isShown || this.palette.isOpen || this.menuLayer.isOpen;
    }

    /** Whether Esc closes the Peek: a question or the screen-share picker in front of it answers the key first. */
    private get peekHasEscape(): boolean {
        return (
            this.peek.isShown &&
            !this.palette.isOpen &&
            !this.menuLayer.isOpen &&
            !this.questions.current &&
            !this.shareSources.offer
        );
    }

    // #endregion

    // #region Constructors

    public constructor(
        session: Session,
        commands: WindowCommands,
        palette: WindowPalette,
        peek: WindowPeek,
        recentTabs: RecentTabHold,
        menuLayer: MenuLayer,
        questions: WindowQuestions,
        shareSources: WindowShareSources,
    ) {
        this.session = session;
        this.menuLayer = menuLayer;
        this.questions = questions;
        this.shareSources = shareSources;
        this.commands = commands;
        this.palette = palette;
        this.peek = peek;
        this.recentTabs = recentTabs;
        this.bindings = $derived(this.session.state.shortcuts?.bindings ?? []);
        this.unavailable = $derived(this.session.state.windows.get(this.session.windowId)?.unavailableCommands);
        $effect(() => untrack(() => this.install()));
        $effect(() => untrack(() => this.listenForRecentTabs()));
        $effect(() => this.bind());
    }

    // #endregion

    // #region Actions - Binding

    /** Binds the keys the window answers now, telling the shell when they changed. */
    private bind(): void {
        const bindings = this.bindings;
        const unavailable = this.unavailable;
        const holdsKeys = this.recentTabs.held !== null || KeyCapture.shared.isActive;
        const holdsEscape = this.peekHasEscape;
        const revealsTopEdge = Boolean(this.commands.topEdge?.hides) && !this.isCovered;
        untrack(() => {
            this.table = holdsKeys
                ? []
                : [
                      ...(holdsEscape ? InterfaceShortcut.closePeek.bindings : []),
                      ...InterfaceShortcut.openSettings.bindings,
                      ...InterfaceShortcut.focusNextRegion.bindings,
                      ...InterfaceShortcut.focusPreviousRegion.bindings,
                      ...WindowShortcuts.commandBindings(bindings, unavailable),
                      // A command the person gave the same keys has them first.
                      ...(revealsTopEdge ? InterfaceShortcut.revealTopEdge.bindings : []),
                  ];
            const shell = this.session.shell;
            if (!shell) return;
            const table = JSON.stringify(this.table);
            if (table === this.sent) return;
            this.sent = table;
            void shell.shortcuts(this.table);
        });
    }

    /**
     * The shell's table of the keys each command answers to, its other chords
     * after the ones it shows, without the commands this window has no use
     * for now. A key no page may have stays the window's all the same.
     */
    public static commandBindings(
        bindings: readonly ShortcutBinding[],
        unavailable: readonly BrowserCommand[] = [],
    ): ShellShortcut[] {
        return bindings
            .filter((binding) => binding.command.isReservedFromPages || !unavailable.includes(binding.command))
            .flatMap((binding) => {
                const alternates = binding.alternates.map((alternate) => alternate.keys);
                return (binding.keys ? [binding.keys, ...alternates] : alternates).flatMap((keys) =>
                    WindowShortcuts.boundKey(binding, new ShortcutKeys(keys)),
                );
            });
    }

    /**
     * The shell's binding of `keys` to `binding`'s command, or none for keys
     * Windows has no code for or that hold the Windows key, which are the
     * system's. The keys that step through recent tabs reach the interface, or
     * a page, before the shell takes them: Chromium drops the key-ups that
     * follow a key-down the browser takes from a document, and the switcher
     * needs the release.
     */
    private static boundKey(binding: ShortcutBinding, keys: ShortcutKeys): ShellShortcut[] {
        if (keys.code === null || keys.belongToSystem) return [];
        return [
            {
                command: binding.command.name,
                key: keys.code,
                control: keys.control,
                shift: keys.shift,
                alt: keys.alt,
                beforePage: binding.preference.runsBeforePage,
                secondPress: binding.preference.takesSecondPress,
                yieldsToText: binding.yieldsToTextEditing || binding.command.recentTabDirection !== null,
            },
        ];
    }

    // #endregion

    // #region Actions - Running

    /** Starts running commands from the shell, or from the window's own keys; answers the call that stops. */
    private install(): () => void {
        const shell = this.session.shell;
        if (shell) {
            const regionKey = (event: KeyboardEvent): void => {
                const own = [InterfaceShortcut.focusNextRegion, InterfaceShortcut.revealTopEdge];
                const isOwn = own.some(({ bindings }) => bindings[0]?.key === event.keyCode);
                if (isOwn && !event.defaultPrevented) this.pressed(event);
            };
            window.addEventListener("keydown", regionKey);
            shell.onShortcut = (name): void => this.ran(name);
            shell.onPageZoomStep = (pageId, zoomIn): void => this.commands.context.stepPageZoom(pageId, zoomIn);
            shell.onPageKept = (name): void => this.pageKept(name);
            if (this.session.platform.supportsTaskbarIntegration && this.session.role.savesWindow) {
                void this.session.core
                    .query(TaskbarCommands())
                    .then((choices) =>
                        shell.taskbarCommands(
                            choices.map((choice) => ({
                                command: choice.command.name,
                                title: choice.title,
                            })),
                        ),
                    )
                    .catch(() => undefined);
            }
            return (): void => {
                shell.onShortcut = undefined;
                shell.onPageZoomStep = undefined;
                shell.onPageKept = undefined;
                window.removeEventListener("keydown", regionKey);
                WindowNotices.shared.dismiss(WindowShortcuts.pressAgainKey);
            };
        }
        const onKey = (event: KeyboardEvent): void => this.pressed(event);
        window.addEventListener("keydown", onKey);
        return (): void => window.removeEventListener("keydown", onKey);
    }

    /** Runs what the shell named: one of the window's own keys, or one of the core's commands. */
    private ran(name: string): void {
        const own = InterfaceShortcut.named(name);
        if (own) {
            own.run(this.commands);
            return;
        }
        const command = BrowserCommand.named(name);
        if (command) this.commands.run(command, this.keysOf(command));
    }

    /** A key a development window heard: as the shell does, keys that yield to text editing are a field's while one has the keyboard. */
    private pressed(event: KeyboardEvent): void {
        const bound = this.table.find(
            (shortcut) =>
                shortcut.key === event.keyCode &&
                shortcut.control === event.ctrlKey &&
                shortcut.shift === event.shiftKey &&
                shortcut.alt === event.altKey &&
                !event.metaKey,
        );
        if (!bound || (bound.yieldsToText && WindowShortcuts.editsText(document.activeElement))) return;
        event.preventDefault();
        this.ran(bound.command);
    }

    /** A page kept the keys, so the window says how to run the command instead, as the Mac's does. */
    private pageKept(name: string | null): void {
        const binding = name ? this.bindings.find((candidate) => candidate.command.name === name) : undefined;
        if (!binding?.keys) {
            WindowNotices.shared.dismiss(WindowShortcuts.pressAgainKey);
            return;
        }
        WindowNotices.shared.post({
            message: `Press ${new ShortcutKeys(binding.keys).text} Again to ${binding.command.title}`,
            symbol: "keyboard",
            key: WindowShortcuts.pressAgainKey,
        });
    }

    private keysOf(command: BrowserCommand): ShortcutKeys | null {
        const keys = this.bindings.find((binding) => binding.command === command)?.keys;
        return keys ? new ShortcutKeys(keys) : null;
    }

    /** Whether `element` takes typing: a text field, a text area or editable content. */
    public static editsText(element: Element | null): boolean {
        if (element instanceof HTMLInputElement) return !WindowShortcuts.untypedInputs.has(element.type);
        return element instanceof HTMLTextAreaElement || (element instanceof HTMLElement && element.isContentEditable);
    }

    // #endregion

    // #region Actions - Recent Tabs

    /**
     * Hears the keys that step through recent tabs wherever the interface has
     * the keyboard, before the shell does, and every key let go, which the
     * switcher's release needs. A field recording keys and an open menu hear
     * every key themselves.
     */
    private listenForRecentTabs(): (() => void) | undefined {
        if (!this.session.shell) return undefined;
        const onKeyDown = (event: KeyboardEvent): void => this.recentTabKey(event);
        const onKeyUp = (event: KeyboardEvent): void => this.recentTabs.keyUp(event);
        globalThis.addEventListener("keydown", onKeyDown, true);
        globalThis.addEventListener("keyup", onKeyUp, true);
        return (): void => {
            globalThis.removeEventListener("keydown", onKeyDown, true);
            globalThis.removeEventListener("keyup", onKeyUp, true);
        };
    }

    private recentTabKey(event: KeyboardEvent): void {
        if (this.recentTabs.isHolding || event.repeat || KeyCapture.shared.isActive || this.menuLayer.isOpen) return;
        const binding = this.bindings.find(
            (candidate) =>
                candidate.command.recentTabDirection !== null &&
                candidate.keys !== null &&
                new ShortcutKeys(candidate.keys).matches(event),
        );
        if (!binding?.keys) return;
        event.preventDefault();
        event.stopPropagation();
        this.commands.run(binding.command, new ShortcutKeys(binding.keys));
    }

    // #endregion
}
