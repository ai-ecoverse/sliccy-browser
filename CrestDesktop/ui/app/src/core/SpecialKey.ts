import { ShortcutSpecialKey } from "@crest/contracts";

/**
 * How Windows and the DOM name each of the core's special keys: its Windows
 * virtual-key code, which Chromium's accelerators match, and the
 * `KeyboardEvent.key` that presses it. The core's
 * `ShortcutSpecialKey` is the key itself; this is the one place the interface
 * pairs it with what only Windows knows.
 */
export class SpecialKey {
    // #region Static Variables

    public static readonly tab = new SpecialKey(ShortcutSpecialKey.tab, 0x09, "Tab");
    public static readonly leftArrow = new SpecialKey(ShortcutSpecialKey.leftArrow, 0x25, "ArrowLeft");
    public static readonly rightArrow = new SpecialKey(ShortcutSpecialKey.rightArrow, 0x27, "ArrowRight");
    public static readonly upArrow = new SpecialKey(ShortcutSpecialKey.upArrow, 0x26, "ArrowUp");
    public static readonly downArrow = new SpecialKey(ShortcutSpecialKey.downArrow, 0x28, "ArrowDown");
    public static readonly escape = new SpecialKey(ShortcutSpecialKey.escape, 0x1b, "Escape");
    public static readonly returnKey = new SpecialKey(ShortcutSpecialKey.returnKey, 0x0d, "Enter");
    public static readonly delete = new SpecialKey(ShortcutSpecialKey.delete, 0x08, "Backspace");
    public static readonly forwardDelete = new SpecialKey(ShortcutSpecialKey.forwardDelete, 0x2e, "Delete");
    public static readonly home = new SpecialKey(ShortcutSpecialKey.home, 0x24, "Home");
    public static readonly end = new SpecialKey(ShortcutSpecialKey.end, 0x23, "End");
    public static readonly pageUp = new SpecialKey(ShortcutSpecialKey.pageUp, 0x21, "PageUp");
    public static readonly pageDown = new SpecialKey(ShortcutSpecialKey.pageDown, 0x22, "PageDown");
    public static readonly space = new SpecialKey(ShortcutSpecialKey.space, 0x20, " ");

    /** The keypad's keys, which have codes of their own but report what the keys that type the same do. */
    public static readonly keypadPlus = new SpecialKey(ShortcutSpecialKey.keypadPlus, 0x6b, null);
    public static readonly keypadMinus = new SpecialKey(ShortcutSpecialKey.keypadMinus, 0x6d, null);
    public static readonly keypadZero = new SpecialKey(ShortcutSpecialKey.keypadZero, 0x60, null);

    /** F1 to F20, whose codes follow one another from F1's, each named by its number. */
    private static readonly functionKeys: readonly SpecialKey[] = ShortcutSpecialKey.all
        .filter((key) => key.functionKeyNumber !== null)
        .map((key) => {
            const number = key.functionKeyNumber ?? 0;
            return new SpecialKey(key, 0x6f + number, `F${number}`);
        });

    public static readonly all: readonly SpecialKey[] = [
        SpecialKey.tab,
        SpecialKey.leftArrow,
        SpecialKey.rightArrow,
        SpecialKey.upArrow,
        SpecialKey.downArrow,
        SpecialKey.escape,
        SpecialKey.returnKey,
        SpecialKey.delete,
        SpecialKey.forwardDelete,
        SpecialKey.home,
        SpecialKey.end,
        SpecialKey.pageUp,
        SpecialKey.pageDown,
        SpecialKey.space,
        SpecialKey.keypadPlus,
        SpecialKey.keypadMinus,
        SpecialKey.keypadZero,
        ...SpecialKey.functionKeys,
    ];

    // #endregion

    // #region Variables

    /** The core's key, whose name a shortcut keeps. */
    public readonly key: ShortcutSpecialKey;

    /** The Windows virtual-key code that presses the key. */
    public readonly code: number;

    /** How Windows writes the key in a shortcut, such as Page Up. */
    public readonly title: string;

    /** The `KeyboardEvent.key` only a press of the key reports, or null for a keypad key. */
    public readonly domKey: string | null;

    // #endregion

    // #region Constructors

    private constructor(key: ShortcutSpecialKey, code: number, domKey: string | null) {
        this.key = key;
        this.code = code;
        this.title = key.windowsName?.title ?? key.glyph ?? key.name;
        this.domKey = domKey;
    }

    // #endregion

    // #region Actions - Lookup

    /** The key a shortcut names by the core's name for it. */
    public static named(name: string): SpecialKey | undefined {
        return SpecialKey.all.find((candidate) => candidate.key.name === name);
    }

    /** The key `event` presses, or none for a key that is not special. */
    public static pressedBy(event: KeyboardEvent): SpecialKey | undefined {
        return SpecialKey.all.find((candidate) => candidate.matches(event));
    }

    /** Whether `event` presses this key. */
    public matches(event: KeyboardEvent): boolean {
        return event.key === this.domKey;
    }

    // #endregion
}
