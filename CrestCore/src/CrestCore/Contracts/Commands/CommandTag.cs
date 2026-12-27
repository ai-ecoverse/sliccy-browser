namespace CrestCore.Contracts;

/// What a command is about beyond its section, such as clearing things away: a
/// word that finds related commands wherever they are listed. A command names
/// its own, except for a tag that follows from what the command is, which
/// nobody writes. `All` is append-only, since one travels as its index.
public sealed class CommandTag {
    #region Static Variables

    public static readonly CommandTag Privacy = new(name: "privacy", title: "Privacy", symbol: "hand.raised",
        searchTerms: "private tracking", follows: command => command.Section == CommandSection.Privacy, isAlsoWritten: true);

    public static readonly CommandTag CleanUp = new(name: "cleanUp", title: "Clean Up", symbol: "sparkles",
        searchTerms: "cleanup clear");

    public static readonly CommandTag Organizing = new(name: "organizing", title: "Organizing", symbol: "folder",
        searchTerms: "organize sort");

    public static readonly CommandTag Appearance = new(name: "appearance", title: "Appearance", symbol: "paintbrush",
        searchTerms: "look interface");

    public static readonly CommandTag OnOrOff = new(name: "onOrOff", title: "On or Off", symbol: "switch.2",
        searchTerms: "switch toggle turn enable disable", follows: command => command.HasPageToggle);

    public static IReadOnlyList<CommandTag> All { get; } = [Privacy, CleanUp, Organizing, Appearance, OnOrOff];

    #endregion

    #region Variables

    public string Name { get; }

    [Localized]
    public string Title { get; }

    /// The SF Symbol shown beside it.
    public string Symbol { get; }

    /// More words a search for the tag should match.
    [Localized]
    public string SearchTerms { get; }

    /// Whether a command has the tag for what it is, or null for a tag only
    /// written on commands.
    private readonly Func<BrowserCommand, bool>? follows;

    /// Whether a command it does not follow for may still name it.
    private readonly bool isAlsoWritten;

    #endregion

    #region Constructors

    private CommandTag(string name, string title, string symbol, string searchTerms, Func<BrowserCommand, bool>? follows = null,
        bool isAlsoWritten = false) {
        Name = name;
        Title = title;
        Symbol = symbol;
        SearchTerms = searchTerms;
        this.follows = follows;
        this.isAlsoWritten = isAlsoWritten;
    }

    #endregion

    #region Actions - Lookup

    public static CommandTag? Named(string? name) => All.FirstOrDefault(tag => tag.Name == name);

    /// Every tag `command` has: those it was `written` with, and those that
    /// follow from what it is. Throws when a written one follows already.
    internal static IReadOnlyList<CommandTag> Of(BrowserCommand command, IReadOnlyList<CommandTag> written) {
        if (written.FirstOrDefault(tag => tag.follows is { } follows && (follows(command) || !tag.isAlsoWritten)) is { } derived)
            throw new InvalidOperationException($"{command.Name} writes the tag {derived.Name}, which follows from what a command is.");
        return [.. All.Where(tag => written.Contains(tag) || tag.follows?.Invoke(command) == true)];
    }

    #endregion
}
