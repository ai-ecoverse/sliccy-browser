using System.Globalization;

namespace CrestCore.Contracts;

/// A key a shortcut can use that types no character, or that one other key
/// types too, with how the Mac and iPad show and read it, and how Windows does.
///
/// The device store and the shortcut choices earlier releases kept spell a key
/// as its `Name`, so a name never changes. `All` is append-only.
public sealed class ShortcutSpecialKey {
    #region Static Variables

    public static readonly ShortcutSpecialKey Tab = new(name: "tab", glyph: "⇥", KeyName.Tab);
    public static readonly ShortcutSpecialKey LeftArrow = new(name: "leftArrow", glyph: "←", KeyName.LeftArrow,
        turned: () => RightArrow!);
    public static readonly ShortcutSpecialKey RightArrow = new(name: "rightArrow", glyph: "→", KeyName.RightArrow,
        turned: () => LeftArrow);
    public static readonly ShortcutSpecialKey UpArrow = new(name: "upArrow", glyph: "↑", KeyName.UpArrow);
    public static readonly ShortcutSpecialKey DownArrow = new(name: "downArrow", glyph: "↓", KeyName.DownArrow);
    public static readonly ShortcutSpecialKey Escape = new(name: "escape", glyph: "⎋", KeyName.Escape);
    public static readonly ShortcutSpecialKey ReturnKey = new(name: "returnKey", glyph: "↩", KeyName.ReturnKey, onWindows: KeyName.Enter);
    public static readonly ShortcutSpecialKey Delete = new(name: "delete", glyph: "⌫", KeyName.Delete, onWindows: KeyName.Backspace);
    public static readonly ShortcutSpecialKey ForwardDelete = new(name: "forwardDelete", glyph: "⌦", KeyName.ForwardDelete,
        onWindows: KeyName.Delete);
    public static readonly ShortcutSpecialKey Home = new(name: "home", glyph: "↖", KeyName.Home);
    public static readonly ShortcutSpecialKey End = new(name: "end", glyph: "↘", KeyName.End);
    public static readonly ShortcutSpecialKey PageUp = new(name: "pageUp", glyph: "⇞", KeyName.PageUp);
    public static readonly ShortcutSpecialKey PageDown = new(name: "pageDown", glyph: "⇟", KeyName.PageDown);
    // The space bar has no glyph, so a list names it.
    public static readonly ShortcutSpecialKey Space = new(name: "space", glyph: null, KeyName.Space);
    public static readonly ShortcutSpecialKey F1 = FunctionKey(1);
    public static readonly ShortcutSpecialKey F2 = FunctionKey(2);
    public static readonly ShortcutSpecialKey F3 = FunctionKey(3);
    public static readonly ShortcutSpecialKey F4 = FunctionKey(4);
    public static readonly ShortcutSpecialKey F5 = FunctionKey(5);
    public static readonly ShortcutSpecialKey F6 = FunctionKey(6);
    public static readonly ShortcutSpecialKey F7 = FunctionKey(7);
    public static readonly ShortcutSpecialKey F8 = FunctionKey(8);
    public static readonly ShortcutSpecialKey F9 = FunctionKey(9);
    public static readonly ShortcutSpecialKey F10 = FunctionKey(10);
    public static readonly ShortcutSpecialKey F11 = FunctionKey(11);
    public static readonly ShortcutSpecialKey F12 = FunctionKey(12);
    public static readonly ShortcutSpecialKey F13 = FunctionKey(13);
    public static readonly ShortcutSpecialKey F14 = FunctionKey(14);
    public static readonly ShortcutSpecialKey F15 = FunctionKey(15);
    public static readonly ShortcutSpecialKey F16 = FunctionKey(16);
    public static readonly ShortcutSpecialKey F17 = FunctionKey(17);
    public static readonly ShortcutSpecialKey F18 = FunctionKey(18);
    public static readonly ShortcutSpecialKey F19 = FunctionKey(19);
    public static readonly ShortcutSpecialKey F20 = FunctionKey(20);
    // Windows tells these keys from the ones that type the same elsewhere.
    public static readonly ShortcutSpecialKey KeypadPlus = new(name: "keypadPlus", glyph: null, KeyName.KeypadPlus);
    public static readonly ShortcutSpecialKey KeypadMinus = new(name: "keypadMinus", glyph: null, KeyName.KeypadMinus);
    public static readonly ShortcutSpecialKey KeypadZero = new(name: "keypadZero", glyph: null, KeyName.KeypadZero);

    public static IReadOnlyList<ShortcutSpecialKey> All { get; } = [
        Tab, LeftArrow, RightArrow, UpArrow, DownArrow, Escape, ReturnKey, Delete, ForwardDelete, Home, End, PageUp, PageDown,
        Space, F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12, F13, F14, F15, F16, F17, F18, F19, F20,
        KeypadPlus, KeypadMinus, KeypadZero
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// The glyph a Mac or iPad shows for the key, or a function key's number
    /// on every platform; null where the key's name stands for it.
    public string? Glyph { get; }

    /// What a Mac or iPad calls the key, or null for a function key, which is
    /// its glyph everywhere.
    public KeyName? AppleName { get; }

    /// What Windows calls the key, which it shows in words, or null for a
    /// function key.
    public KeyName? WindowsName { get; }

    /// A function key's number, counting from one.
    public int? FunctionKeyNumber { get; }

    /// Whether the key makes a shortcut without a modifier: a function key
    /// types nothing into a text field, so it can stand alone.
    public bool StandsAlone => FunctionKeyNumber is not null;

    /// The arrow that points the other way across the screen, or null for any
    /// key but ← and →.
    internal ShortcutSpecialKey? Turned => turned?.Invoke();

    private readonly Func<ShortcutSpecialKey>? turned;

    #endregion

    #region Constructors

    private ShortcutSpecialKey(string name, string? glyph, KeyName? called, KeyName? onWindows = null, int? functionKeyNumber = null,
        Func<ShortcutSpecialKey>? turned = null) {
        Name = name;
        Glyph = glyph;
        AppleName = called;
        WindowsName = onWindows ?? called;
        FunctionKeyNumber = functionKeyNumber;
        this.turned = turned;
    }

    private static ShortcutSpecialKey FunctionKey(int number) {
        string digits = number.ToString(CultureInfo.InvariantCulture);
        return new(name: "f" + digits, glyph: "F" + digits, called: null, functionKeyNumber: number);
    }

    #endregion

    #region Actions - Lookup

    public static ShortcutSpecialKey? Named(string? name) => All.FirstOrDefault(key => key.Name == name);

    #endregion

    #region Actions - Drawing

    /// The key as `platform` shows and reads it.
    internal KeyCap Cap(DevicePlatform platform) =>
        platform.HasCommandKey || FunctionKeyNumber is not null ? new(Glyph, AppleName) : new(Text: null, WindowsName);

    #endregion
}
