using CrestCore.Contracts;

namespace CrestCore.Domain;

/// A command under the names a person reads, and the one rule every list of
/// commands is searched by. `Detail` holds every other word that finds it:
/// its short title, search terms and tags, and its English names where its
/// title is translated.
internal sealed record SearchedCommand(BrowserCommand Command, string Title, string SectionTitle, string Detail, bool IsTranslated) {
    #region Actions - Naming

    /// The command while the shown page makes it `actionTitle`, such as Hide
    /// Reader. A translated title stays, since only the platform translates.
    public SearchedCommand Switching(string actionTitle) =>
        IsTranslated ? this with { Detail = $"{Detail} {actionTitle}" } : this with { Title = actionTitle };

    #endregion

    #region Actions - Matching

    /// How well `query` names the command, by its title, or for less by any
    /// other word that finds it, or else by its title's initials; null when
    /// it doesn't, and zero before anything is typed.
    public int? Score(PaletteQuery query) => query.IsEmpty ? 0 : query.Score(Title, Detail) ?? query.Initials(Title);

    /// How well the letters of `query` scattered through the title find the
    /// command, which counts only where nothing is named; null when they don't.
    public int? LooseScore(PaletteQuery query) => query.Scatters(Title);

    /// Those of `commands` that `query` names, in their order, each with how
    /// well, or those holding its letters scattered where it names none.
    public static IReadOnlyList<(SearchedCommand Command, int Score)> Found(IReadOnlyList<SearchedCommand> commands, PaletteQuery query) {
        var named = Scored(commands, command => command.Score(query));
        return named.Count > 0 ? named : Scored(commands, command => command.LooseScore(query));
    }

    private static List<(SearchedCommand Command, int Score)> Scored(IReadOnlyList<SearchedCommand> commands, Func<SearchedCommand, int?> score) {
        List<(SearchedCommand Command, int Score)> scored = [];
        foreach (var command in commands)
            if (score(command) is { } points) scored.Add((command, points));
        return scored;
    }

    #endregion
}
