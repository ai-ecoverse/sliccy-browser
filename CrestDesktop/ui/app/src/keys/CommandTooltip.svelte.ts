import type { Attachment } from "svelte/attachments";

import type { BrowserCommand, FixedShortcut, KeyCap } from "@crest/contracts";

import { CommandKeys, type ShownKeys } from "./CommandKeys.svelte";
import { TooltipPresenter } from "./TooltipPresenter.svelte";

// #region Types

/** What a tooltip says, as the Mac's `CrestTooltip`. */
export interface Tooltip {
    readonly title: string;
    /** The line under the title, such as why the control is off now, or null for a tooltip of one line. */
    readonly reason: string | null;
    readonly caps: readonly KeyCap[];
}

/** What a control does, which its tooltip names with the keys that do the same. */
export interface CommandTip {
    readonly command?: BrowserCommand | null;
    /** The keys Windows keeps for it, where it is no command. */
    readonly fixed?: FixedShortcut;
    /** What the control calls itself, or the command's own title. */
    readonly title?: string;
    readonly reason?: string | null;
    /** Whether the keys do now what the control does, to what it does it to; the tooltip shows none otherwise. */
    readonly showsKeys?: boolean;
}

// #endregion

/**
 * Says what a control does as the pointer rests on it, with the keys the
 * person runs it by, as the Mac's `commandHelp` does:
 * `<button {@attach CommandTooltip.of(() => ({ command: BrowserCommand.back }))}>`.
 * It takes the place of `title`, so a control never wears both. Assistive
 * technology hears the keys as the control's `aria-keyshortcuts`, and the
 * title as its description where the control calls itself something else and
 * describes itself no other way.
 */
export class CommandTooltip {
    // #region Static Variables

    private static readonly description = "aria-description";

    // #endregion

    // #region Variables

    private readonly describe: () => CommandTip | null;

    // #endregion

    // #region Constructors

    private constructor(describe: () => CommandTip | null) {
        this.describe = describe;
    }

    // #endregion

    // #region Actions - Attaching

    /** The tooltip of the control `describe` reads as it is now, or none while it answers null. */
    public static of(describe: () => CommandTip | null): Attachment {
        const tooltip = new CommandTooltip(describe);
        return (element) => tooltip.attach(element);
    }

    private attach(element: Element): () => void {
        const describesItself = element.hasAttribute(CommandTooltip.description);
        $effect(() => {
            const tip = this.describe();
            CommandTooltip.set(element, "aria-keyshortcuts", this.keysOf(tip).announced);
            if (describesItself) return;
            const name = element.getAttribute("aria-label") ?? element.textContent.trim();
            CommandTooltip.set(element, CommandTooltip.description, tip?.title === name ? undefined : tip?.title);
        });
        return TooltipPresenter.shared.watch(element, () => this.read());
    }

    private static set(element: Element, attribute: string, value: string | null | undefined): void {
        if (value) element.setAttribute(attribute, value);
        else element.removeAttribute(attribute);
    }

    // #endregion

    // #region Actions - Reading

    private read(): Tooltip | null {
        const tip = this.describe();
        if (!tip) return null;
        const title = tip.title ?? tip.command?.title ?? tip.fixed?.title;
        return title ? { title, reason: tip.reason ?? null, caps: this.keysOf(tip).caps } : null;
    }

    private keysOf(tip: CommandTip | null): ShownKeys {
        if (!tip || tip.showsKeys === false) return CommandKeys.none;
        return tip.fixed ? CommandKeys.shared.ofFixed(tip.fixed) : CommandKeys.shared.of(tip.command ?? null);
    }

    // #endregion
}
