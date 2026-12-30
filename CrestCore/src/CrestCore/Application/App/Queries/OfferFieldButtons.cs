using CrestCore.Application;

namespace CrestCore.Contracts;

/// The actions the address field `FieldId` may still take a button for in
/// `Layout`, by section: each this device offers that the layout places
/// nowhere, while the field has room for another. Nothing changes, so an
/// editor asks as it offers them.
public sealed record OfferFieldButtons(DeviceLayout Layout, Guid FieldId) : Query<LayoutActionOffers> {
    #region Actions - Answering

    internal override LayoutActionOffers Answer(CrestApp app) =>
        new(Layout.Pieces().FirstOrDefault(piece => piece.Id == FieldId)?.Component is { } field
            ? LayoutActionSection.Of(app.OfferedButtons().Where(command => field.Takes(command, Layout)), Layout) : []);

    #endregion
}
