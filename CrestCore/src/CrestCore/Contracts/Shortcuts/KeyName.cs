namespace CrestCore.Contracts;

/// What a person calls a key whose name is not simply what it types: a
/// modifier, a key that types nothing, or a punctuation mark, which reads
/// badly or not at all as itself. `All` is append-only, since a key travels
/// as its index.
public sealed class KeyName {
    #region Static Variables

    public static readonly KeyName Control = new(name: "control", title: "Control", spokenName: "control", shortForms: ["ctrl"]);
    public static readonly KeyName Option = new(name: "option", title: "Option", spokenName: "option", shortForms: ["opt", "alt"]);
    public static readonly KeyName Shift = new(name: "shift", title: "Shift", spokenName: "shift");
    public static readonly KeyName Command = new(name: "command", title: "Command", spokenName: "command", shortForms: ["cmd"]);
    public static readonly KeyName Ctrl = new(name: "ctrl", title: "Ctrl", spokenName: "control");
    public static readonly KeyName Alt = new(name: "alt", title: "Alt", spokenName: "alt");
    public static readonly KeyName WindowsLogo = new(name: "windowsLogo", title: "Win", spokenName: "windows");
    public static readonly KeyName Tab = new(name: "tab", title: "Tab", spokenName: "tab");
    public static readonly KeyName LeftArrow = new(name: "leftArrow", title: "Left Arrow", spokenName: "left arrow");
    public static readonly KeyName RightArrow = new(name: "rightArrow", title: "Right Arrow", spokenName: "right arrow");
    public static readonly KeyName UpArrow = new(name: "upArrow", title: "Up Arrow", spokenName: "up arrow");
    public static readonly KeyName DownArrow = new(name: "downArrow", title: "Down Arrow", spokenName: "down arrow");
    public static readonly KeyName Escape = new(name: "escape", title: "Esc", spokenName: "escape");
    public static readonly KeyName ReturnKey = new(name: "returnKey", title: "Return", spokenName: "return");
    public static readonly KeyName Enter = new(name: "enter", title: "Enter", spokenName: "enter");
    public static readonly KeyName Delete = new(name: "delete", title: "Delete", spokenName: "delete");
    public static readonly KeyName Backspace = new(name: "backspace", title: "Backspace", spokenName: "backspace");
    public static readonly KeyName ForwardDelete = new(name: "forwardDelete", title: "Forward Delete", spokenName: "forward delete");
    public static readonly KeyName Home = new(name: "home", title: "Home", spokenName: "home");
    public static readonly KeyName End = new(name: "end", title: "End", spokenName: "end");
    public static readonly KeyName PageUp = new(name: "pageUp", title: "Page Up", spokenName: "page up");
    public static readonly KeyName PageDown = new(name: "pageDown", title: "Page Down", spokenName: "page down");
    public static readonly KeyName Space = new(name: "space", title: "Space", spokenName: "space");
    public static readonly KeyName Comma = Typing(",", name: "comma", spokenName: "comma");
    public static readonly KeyName Period = Typing(".", name: "period", spokenName: "period");
    public static readonly KeyName Slash = Typing("/", name: "slash", spokenName: "slash");
    public static readonly KeyName Backslash = Typing("\\", name: "backslash", spokenName: "backslash");
    public static readonly KeyName Semicolon = Typing(";", name: "semicolon", spokenName: "semicolon");
    public static readonly KeyName Apostrophe = Typing("'", name: "apostrophe", spokenName: "apostrophe");
    public static readonly KeyName GraveAccent = Typing("`", name: "graveAccent", spokenName: "grave accent");
    public static readonly KeyName LeftBracket = Typing("[", name: "leftBracket", spokenName: "left bracket");
    public static readonly KeyName RightBracket = Typing("]", name: "rightBracket", spokenName: "right bracket");
    public static readonly KeyName Minus = Typing("-", name: "minus", spokenName: "minus");
    public static readonly KeyName Plus = Typing("+", name: "plus", spokenName: "plus");
    public static readonly KeyName EqualSign = Typing("=", name: "equalSign", spokenName: "equals");

    public static readonly KeyName KeypadPlus = new(name: "keypadPlus", title: "Num +", spokenName: "keypad plus");
    public static readonly KeyName KeypadMinus = new(name: "keypadMinus", title: "Num -", spokenName: "keypad minus");
    public static readonly KeyName KeypadZero = new(name: "keypadZero", title: "Num 0", spokenName: "keypad zero");

    public static IReadOnlyList<KeyName> All { get; } = [
        Control, Option, Shift, Command, Ctrl, Alt, WindowsLogo, Tab, LeftArrow, RightArrow, UpArrow, DownArrow, Escape, ReturnKey,
        Enter, Delete, Backspace, ForwardDelete, Home, End, PageUp, PageDown, Space, Comma, Period, Slash, Backslash, Semicolon,
        Apostrophe, GraveAccent, LeftBracket, RightBracket, Minus, Plus, EqualSign, KeypadPlus,
        KeypadMinus, KeypadZero
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// What a key's box says where no glyph stands for the key, or null for
    /// one that shows the character it types.
    [Localized]
    public string? Title { get; }

    /// How assistive technology reads the key.
    [Localized]
    public string SpokenName { get; }

    /// The character the key types, or null for one that types none.
    public string? Character { get; }

    /// How people write the key for short, which finds it in a search too.
    internal IReadOnlyList<string> ShortForms { get; }

    #endregion

    #region Constructors

    private KeyName(string name, string? title, string spokenName, string? character = null,
        IReadOnlyList<string>? shortForms = null) {
        Name = name;
        Title = title;
        SpokenName = spokenName;
        Character = character;
        ShortForms = shortForms ?? [];
    }

    private static KeyName Typing(string character, string name, string spokenName) => new(name, title: null, spokenName, character);

    #endregion

    #region Actions - Lookup

    public static KeyName? Named(string? name) => All.FirstOrDefault(key => key.Name == name);

    /// The name of the key that types `character`, or null for a letter, a
    /// digit or any other character read as itself.
    internal static KeyName? OfCharacter(string character) => All.FirstOrDefault(key => key.Character == character);

    #endregion
}
