using CrestCore.Domain;

using static CrestCore.Contracts.ShortcutModifiers;

namespace CrestCore.Contracts;

/// Keys a platform keeps for something of its own rather than one of Crest's
/// commands: the shortcut settings list them, so a person can see who holds
/// their keys. Nobody can change them, though a command may take those that
/// give way. `All` is append-only, since one
/// travels as its index.
public sealed class FixedShortcut {
    #region Static Variables

    public static readonly FixedShortcut Settings = new(name: "settings", title: "Settings", symbol: "gearshape", [
        new(DevicePlatform.Desktop, new(",", IsSpecialKey: false, Command)),
        new(DevicePlatform.Windows, new(",", IsSpecialKey: false, Command))
    ]);

    public static readonly FixedShortcut Quit = new(name: "quit", title: "Quit Crest", symbol: "power",
        [new(DevicePlatform.Desktop, new("q", IsSpecialKey: false, Command))]);

    /// The Mac gives Hide's keys to a command a person chose them for, and
    /// Hide has none until they choose others.
    public static readonly FixedShortcut Hide = new(name: "hide", title: "Hide Crest", symbol: "eye.slash",
        [new(DevicePlatform.Desktop, new("h", IsSpecialKey: false, Command))], givesWay: true);

    public static readonly FixedShortcut ToggleFullScreen = new(name: "toggleFullScreen", title: "Enter or Exit Full Screen",
        symbol: "arrow.up.left.and.arrow.down.right", [new(DevicePlatform.Desktop, new("f", IsSpecialKey: false, Command | Control))]);

    /// Escape closes a Peek while one shows, before its page has the key.
    public static readonly FixedShortcut ClosePeek = new(name: "closePeek", title: "Close Peek", symbol: "xmark",
        [new(DevicePlatform.Windows, new(ShortcutSpecialKey.Escape.Name, IsSpecialKey: true, None))]);

    /// Alt pressed and let go on its own, so its keys name no key beside it.
    public static readonly FixedShortcut ShowAppMenu = new(name: "showAppMenu", title: "Open the App Menu",
        symbol: "filemenu.and.selection", [new(DevicePlatform.Windows, new(Key: "", IsSpecialKey: false, Option))]);

    public static readonly FixedShortcut FocusNextRegion = new(name: "focusNextRegion", title: "Go to the Next Part of the Window",
        symbol: "arrow.right.square", [new(DevicePlatform.Windows, new(ShortcutSpecialKey.F6.Name, IsSpecialKey: true, None))]);

    public static readonly FixedShortcut FocusPreviousRegion = new(name: "focusPreviousRegion",
        title: "Go to the Previous Part of the Window", symbol: "arrow.left.square",
        [new(DevicePlatform.Windows, new(ShortcutSpecialKey.F6.Name, IsSpecialKey: true, Shift))]);

    public static readonly FixedShortcut HideOthers = OnMac(name: "hideOthers", title: "Hide Others", symbol: "eye.slash", "h", Command | Option);
    public static readonly FixedShortcut Minimize = OnMac(name: "minimize", title: "Minimize", symbol: "minus.rectangle", "m");

    /// A text field keeps its own editing keys whatever command a person
    /// gives them to: the command then has them everywhere else.
    public static readonly FixedShortcut Undo = OnMac(name: "undo", title: "Undo", symbol: "arrow.uturn.backward", "z");
    public static readonly FixedShortcut Redo = OnMac(name: "redo", title: "Redo", symbol: "arrow.uturn.forward", "z", Command | Shift);
    public static readonly FixedShortcut Cut = OnMac(name: "cut", title: "Cut", symbol: "scissors", "x");
    public static readonly FixedShortcut Copy = OnMac(name: "copy", title: "Copy", symbol: "doc.on.doc", "c");
    public static readonly FixedShortcut Paste = OnMac(name: "paste", title: "Paste", symbol: "clipboard", "v");
    public static readonly FixedShortcut SelectAll = OnMac(name: "selectAll", title: "Select All", symbol: "square.dashed", "a");

    /// The title bar with its minimize, maximize and close buttons, while a
    /// window's top edge hides it. A command a person gives the keys to has
    /// them instead.
    public static readonly FixedShortcut RevealTopEdge = new(name: "revealTopEdge", title: "Go to the Hidden Title Bar",
        symbol: "macwindow", [new(DevicePlatform.Windows, new(ShortcutSpecialKey.F8.Name, IsSpecialKey: true, None))], givesWay: true);

    public static IReadOnlyList<FixedShortcut> All { get; } = [
        Settings, Quit, Hide, ToggleFullScreen, ClosePeek, ShowAppMenu, FocusNextRegion, FocusPreviousRegion, HideOthers, Minimize,
        Undo, Redo, Cut, Copy, Paste, SelectAll, RevealTopEdge
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the keys do, as the shortcut settings list it.
    [Localized]
    public string Title { get; }

    /// The SF Symbol shown beside it.
    public string Symbol { get; }

    /// The keys on each platform that keeps them.
    public IReadOnlyList<ShortcutDefault> Shortcuts { get; }

    /// Whether a person may still give the keys to a command, which then has
    /// them instead, once they are told who has them now.
    public bool GivesWay { get; }

    #endregion

    #region Constructors

    private FixedShortcut(string name, string title, string symbol, IReadOnlyList<ShortcutDefault> shortcuts, bool givesWay = false) {
        Name = name;
        Title = title;
        Symbol = symbol;
        Shortcuts = shortcuts;
        GivesWay = givesWay;
    }

    /// Keys of the Mac's own menus, which give way to a command.
    private static FixedShortcut OnMac(string name, string title, string symbol, string key, ShortcutModifiers modifiers = Command) =>
        new(name, title, symbol, [new(DevicePlatform.Desktop, new(key, IsSpecialKey: false, modifiers))], givesWay: true);

    #endregion

    #region Actions - Lookup

    public static FixedShortcut? Named(string? name) => All.FirstOrDefault(shortcut => shortcut.Name == name);

    /// The keys `platform` keeps, or null where it keeps none for this.
    internal KeyCombination? Keys(DevicePlatform platform) => Shortcuts.FirstOrDefault(shortcut => shortcut.Platform == platform)?.Keys;

    /// What `platform` keeps `chord` for, or null where it is free.
    internal static FixedShortcut? Holding(ShortcutChord chord, DevicePlatform platform) =>
        All.FirstOrDefault(shortcut => shortcut.Keys(platform) is { Key: not "" } keys && ShortcutChord.Of(keys) == chord);

    #endregion
}
