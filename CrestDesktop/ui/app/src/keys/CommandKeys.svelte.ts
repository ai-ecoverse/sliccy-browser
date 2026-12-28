import {
    type BrowserCommand,
    DevicePlatform,
    type FixedShortcut,
    type KeyCap,
    type KeyCombination,
    type ShortcutBinding,
} from "@crest/contracts";

import { ShortcutKeys } from "../core/ShortcutKeys";
import type { Session } from "../Session";

// #region Types

/** The keys a control shows for what it does, and as assistive technology takes them. */
export interface ShownKeys {
    readonly caps: readonly KeyCap[];
    /** The `aria-keyshortcuts` of the control, or none without keys. */
    readonly announced: string | undefined;
}

// #endregion

/**
 * The keys the person set for every command, as they are now, as the Mac's
 * views read them from their `browserShortcuts`. A view names the command and
 * never the keys, and one without keys shows none. Each window is its own
 * document, so the document keeps one, which follows its session.
 */
export class CommandKeys {
    // #region Static Variables

    public static readonly shared = new CommandKeys();

    /** What a control without keys shows. */
    public static readonly none: ShownKeys = { caps: [], announced: undefined };

    // #endregion

    // #region Variables

    private session = $state.raw<Session | null>(null);
    private readonly shown = $derived(
        new Map(
            (this.session?.state.shortcuts?.bindings ?? []).map((binding) => [
                binding.command,
                CommandKeys.shownBy(binding),
            ]),
        ),
    );

    // #endregion

    // #region Constructors

    private constructor() {}

    // #endregion

    // #region Actions - Following

    /** Reads the keys from `session`, the window's own, from now on. */
    public follow(session: Session): void {
        this.session = session;
    }

    // #endregion

    // #region Actions - Reading

    /** `command`'s keys now, none for a command without any. */
    public of(command: BrowserCommand | null): ShownKeys {
        return (command && this.shown.get(command)) ?? CommandKeys.none;
    }

    /** The keys Windows keeps for `shortcut`, none while the person gave them to a command. */
    public ofFixed(shortcut: FixedShortcut): ShownKeys {
        const fixed = this.session?.state.shortcuts?.fixed.find((candidate) => candidate.shortcut === shortcut);
        if (!fixed?.caps.length) return CommandKeys.none;
        const held = shortcut.shortcuts.find((candidate) => candidate.platform === DevicePlatform.windows);
        return CommandKeys.keysOf(fixed.caps, held?.keys ?? null);
    }

    /** The keys of `binding`, none for a command the core binds none to. */
    public static shownBy(binding: ShortcutBinding | undefined): ShownKeys {
        return binding ? CommandKeys.keysOf(binding.caps, binding.keys) : CommandKeys.none;
    }

    private static keysOf(caps: readonly KeyCap[], keys: KeyCombination | null): ShownKeys {
        return { caps, announced: ShortcutKeys.accessibilityText(keys) };
    }

    // #endregion
}
