using CrestCore.Application;

namespace CrestCore.Contracts;

/// Every preset as this device would wear it, to draw before one is chosen,
/// and which the layout already is.
public sealed record OfferLayoutPresets : Query<LayoutPresetOffers> {
    #region Actions - Answering

    internal override LayoutPresetOffers Answer(CrestApp app) => app.Device.PresetOffers;

    #endregion
}
