import { type KeyCap, type KeyCombination, ShortcutModifiers } from "@crest/contracts";

import { PunctuationKey } from "./PunctuationKey";
import { SpecialKey } from "./SpecialKey";

/**
 * The keys of one of the core's shortcuts as Windows presses and writes them:
 * Command is Ctrl, the platform's shortcut key, Option is Alt, and Control is
 * the Windows key, whose shortcuts are the system's and never bound. It
 * matches a key press against them, and reads the keys a press makes, as a
 * shortcut being recorded takes them.
 */
export class ShortcutKeys {
    // #region Static Variables

    /** The letter and digit keys, which are their own virtual-key code. */
    private static readonly ownCodeKey = /^[A-Z0-9]$/;

    // #endregion

    // #region Variables

    public readonly keys: KeyCombination;

    /** The virtual-key code the keys press, or null for a key Windows has no code for. */
    public readonly code: number | null;

    /** How Windows writes the keys, such as Ctrl+Shift+T. */
    public get text(): string {
        const parts: string[] = [];
        if (this.holds(ShortcutModifiers.Command)) parts.push("Ctrl");
        if (this.holds(ShortcutModifiers.Option)) parts.push("Alt");
        if (this.holds(ShortcutModifiers.Shift)) parts.push("Shift");
        parts.push(
            this.keys.isSpecialKey
                ? (SpecialKey.named(this.keys.key)?.title ?? this.keys.key)
                : this.keys.key.toUpperCase(),
        );
        return parts.join("+");
    }

    /** Whether the keys hold the Windows key, which makes them the system's: a window binds none of them. */
    public get belongToSystem(): boolean {
        return this.holds(ShortcutModifiers.Control);
    }

    /** Whether Ctrl is held. */
    public get control(): boolean {
        return this.holds(ShortcutModifiers.Command);
    }

    public get shift(): boolean {
        return this.holds(ShortcutModifiers.Shift);
    }

    /** Whether Alt is held. */
    public get alt(): boolean {
        return this.holds(ShortcutModifiers.Option);
    }

    /** Whether the keys hold a modifier at all, which a held-key switcher needs to know when they are let go. */
    public get holdsModifier(): boolean {
        return this.control || this.shift || this.alt;
    }

    // #endregion

    // #region Constructors

    public constructor(keys: KeyCombination) {
        this.keys = keys;
        this.code = ShortcutKeys.codeOf(keys);
    }

    // #endregion

    // #region Actions - Writing

    /** How a menu writes `keys` beside its row, as Windows writes them; nothing for no keys or the system's own. */
    public static menuText(keys: KeyCombination | null): string | null {
        if (!keys) return null;
        const shortcut = new ShortcutKeys(keys);
        return shortcut.belongToSystem ? null : shortcut.text;
    }

    /** The ARIA spelling of accelerator keys, kept separate from their Windows display text. */
    public static accessibilityText(keys: KeyCombination | null): string | undefined {
        if (!keys) return undefined;
        const shortcut = new ShortcutKeys(keys);
        if (shortcut.belongToSystem) return undefined;
        const parts: string[] = [];
        if (shortcut.control) parts.push("Control");
        if (shortcut.alt) parts.push("Alt");
        if (shortcut.shift) parts.push("Shift");
        const special = keys.isSpecialKey ? SpecialKey.named(keys.key) : undefined;
        // Alt on its own holds no key beside it.
        if (keys.key) parts.push(special === SpecialKey.space ? "Space" : (special?.domKey ?? keys.key.toUpperCase()));
        return parts.join("+");
    }

    /** What the box of one key says. */
    public static capText(cap: KeyCap): string {
        return cap.text ?? cap.name?.title ?? "";
    }

    /** How the keys `caps` show are read aloud, as one thing. */
    public static spokenText(caps: readonly KeyCap[]): string {
        return caps.map((cap) => cap.name?.spokenName ?? cap.text ?? "").join(" ");
    }

    /**
     * The keys of the virtual-key `code` with Ctrl, Shift and Alt as held, as
     * Chromium names a row's accelerator, or null for a key the core names
     * none for.
     */
    public static ofCode(code: number, control: boolean, shift: boolean, alt: boolean): ShortcutKeys | null {
        const key = ShortcutKeys.keyOfCode(code);
        if (key === null) return null;
        let modifiers = 0;
        if (control) modifiers |= ShortcutModifiers.Command;
        if (alt) modifiers |= ShortcutModifiers.Option;
        if (shift) modifiers |= ShortcutModifiers.Shift;
        return new ShortcutKeys({ ...key, modifiers });
    }

    // #endregion

    // #region Actions - Matching

    /** Whether `event` presses exactly these keys. */
    public matches(event: KeyboardEvent): boolean {
        return (
            this.code !== null &&
            !this.belongToSystem &&
            this.code === event.keyCode &&
            this.control === event.ctrlKey &&
            this.shift === event.shiftKey &&
            this.alt === event.altKey &&
            !event.metaKey
        );
    }

    /**
     * The keys `event` makes, as the core keeps a shortcut, or null for a key
     * alone that makes none, such as a modifier going down.
     */
    public static pressed(event: KeyboardEvent): KeyCombination | null {
        const key = ShortcutKeys.keyOf(event);
        if (key === null) return null;
        let modifiers = 0;
        if (event.ctrlKey) modifiers |= ShortcutModifiers.Command;
        if (event.altKey) modifiers |= ShortcutModifiers.Option;
        if (event.shiftKey) modifiers |= ShortcutModifiers.Shift;
        if (event.metaKey) modifiers |= ShortcutModifiers.Control;
        return { ...key, modifiers };
    }

    private holds(modifier: ShortcutModifiers): boolean {
        return (this.keys.modifiers & modifier) !== 0;
    }

    private static keyOfCode(code: number): Omit<KeyCombination, "modifiers"> | null {
        const special = SpecialKey.all.find((candidate) => candidate.code === code);
        if (special) return { key: special.key.name, isSpecialKey: true };
        const typed = ShortcutKeys.typedKeyOfCode(code);
        return typed === null ? null : { key: typed, isSpecialKey: false };
    }

    private static codeOf(keys: KeyCombination): number | null {
        if (keys.isSpecialKey) return SpecialKey.named(keys.key)?.code ?? null;
        const character = keys.key.toUpperCase();
        if (ShortcutKeys.ownCodeKey.test(character)) return character.charCodeAt(0);
        return PunctuationKey.named(keys.key)?.code ?? null;
    }

    /**
     * The key `event` presses, by its name for a special key and otherwise by
     * the key code `matches` finds it by, so the keys recorded are the ones
     * that answer on every keyboard layout, such as Z where another layout
     * has Y; a press an input method hides the code of goes by its place.
     */
    private static keyOf(event: KeyboardEvent): Omit<KeyCombination, "modifiers"> | null {
        const special = SpecialKey.pressedBy(event);
        if (special) return { key: special.key.name, isSpecialKey: true };
        const typed = ShortcutKeys.typedKeyOfCode(event.keyCode) ?? ShortcutKeys.keyInPlace(event.code);
        return typed === null ? null : { key: typed, isSpecialKey: false };
    }

    /** The letter, digit or punctuation the virtual-key `code` presses. */
    private static typedKeyOfCode(code: number): string | null {
        const character = String.fromCharCode(code);
        if (ShortcutKeys.ownCodeKey.test(character)) return character.toLowerCase();
        return PunctuationKey.all.find((candidate) => candidate.code === code)?.character ?? null;
    }

    /** The letter, digit or punctuation the US layout has in `place`, a `KeyboardEvent.code`. */
    private static keyInPlace(place: string): string | null {
        const named = /^(?:Key([A-Z])|Digit(\d))$/.exec(place);
        if (named) return (named[1] ?? named[2]).toLowerCase();
        return PunctuationKey.inPlace(place)?.character ?? null;
    }

    // #endregion
}
