namespace CrestCore.Contracts;

/// What part of the browser a command is about: the group it sits in on the
/// shortcut settings list and in the launcher. Sections are listed in `All`
/// order, and one with no command yet is left out.
public sealed class CommandSection {
    #region Static Variables

    public static readonly CommandSection Navigate = new(name: "navigate", title: "Navigate", symbol: "arrow.left.arrow.right");
    public static readonly CommandSection Page = new(name: "page", title: "Page", symbol: "doc.text");
    public static readonly CommandSection CopyAndShare = new(name: "copyAndShare", title: "Copy and Share", symbol: "square.and.arrow.up");
    public static readonly CommandSection Privacy = new(name: "privacy", title: "Privacy", symbol: "shield");
    public static readonly CommandSection Tabs = new(name: "tabs", title: "Tabs", symbol: "square.on.square");
    public static readonly CommandSection Folders = new(name: "folders", title: "Folders", symbol: "folder");
    public static readonly CommandSection SplitView = new(name: "splitView", title: "Split View", symbol: "rectangle.split.2x1");
    public static readonly CommandSection Spaces = new(name: "spaces", title: "Spaces", symbol: "square.grid.2x2");
    public static readonly CommandSection Library = new(name: "library", title: "Library", symbol: "books.vertical");
    public static readonly CommandSection Extensions = new(name: "extensions", title: "Extensions", symbol: "puzzlepiece.extension");
    public static readonly CommandSection Windows = new(name: "windows", title: "Windows", symbol: "macwindow");
    public static readonly CommandSection View = new(name: "view", title: "View", symbol: "sidebar.left");
    public static readonly CommandSection Developer = new(name: "developer", title: "Developer", symbol: "hammer");
    public static readonly CommandSection Media = new(name: "media", title: "Media", symbol: "play");
    public static readonly CommandSection Crest = new(name: "crest", title: "Crest", symbol: "gearshape");

    public static IReadOnlyList<CommandSection> All { get; } = [
        Navigate, Page, CopyAndShare, Privacy, Tabs, Folders, SplitView, Spaces, Library,
        Extensions, Windows, View, Developer, Media, Crest
    ];

    #endregion

    #region Variables

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// The SF Symbol beside the section where a menu lists it.
    public string Symbol { get; }

    #endregion

    #region Constructors

    private CommandSection(string name, string title, string symbol) {
        Name = name;
        Title = title;
        Symbol = symbol;
    }

    #endregion

    #region Actions - Lookup

    public static CommandSection? Named(string? name) => All.FirstOrDefault(section => section.Name == name);

    #endregion
}
