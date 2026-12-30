using CrestCore.Contracts;

namespace CrestCore.Domain;

/// The commands the platform offers in the palette that what was typed names,
/// once two letters are typed or the person narrowed the palette to them, and
/// the few it offers before anything is typed, in the order each command says.
internal sealed class CommandFinder : PaletteFinder {
    #region Actions - Finding

    internal override IEnumerable<PaletteCandidate> Find(PaletteContext context, PaletteSource source, PaletteQuery query,
        PaletteRankingInput question, bool narrowed) {
        if (!narrowed && query.Text.Length < 2) yield break;
        foreach (var (command, matched) in SearchedCommand.Found([.. question.Commands.Where(command => command.Command.OffersInPalette)], query)) {
            var row = Row(command);
            yield return Scored(context, source, row, context.Matched(query, row, matched), place: null, fallback: null);
        }
    }

    internal override IReadOnlyList<PaletteRow> Resting(PaletteContext context, PaletteRankingInput question) =>
        [.. question.Commands.Where(command => command.Command.OffersInPalette && command.Command.PaletteRest is not null)
            .OrderBy(command => command.Command.PaletteRest)
            .Take(Math.Min(context.Preferences.Limit(PaletteSource.Actions), PaletteSection.Actions.RestingLimit))
            .Select(Row)];

    private static PaletteRow Row(SearchedCommand command) =>
        PaletteRow.Of(PaletteRowKind.Command, command.Title, command.SectionTitle, command.Command.Symbol, command: command.Command);

    #endregion
}
