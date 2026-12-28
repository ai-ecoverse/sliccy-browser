using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// Every action `Layout` may hold as a button that `Search` finds, by
/// section, with what already stands in it: each command with a button that
/// this device offers. `Search` finds one as the palette does, by its names in
/// the person's language and its own, and the best found leads, its section
/// first; empty, it finds them all, in the catalog's order. Nothing changes,
/// so an editor asks as it draws its tray.
public sealed record OfferLayoutActions(DeviceLayout Layout, string Search) : Query<LayoutActionOffers> {
    #region Actions - Answering

    internal override LayoutActionOffers Answer(CrestApp app) {
        var query = new PaletteQuery(Search);
        var found = SearchedCommand.Found([.. app.OfferedButtons().Select(app.Device.Searched)], query);
        return new(LayoutActionSection.Of(found.OrderByDescending(match => match.Score).Select(match => match.Command.Command), Layout));
    }

    #endregion
}
