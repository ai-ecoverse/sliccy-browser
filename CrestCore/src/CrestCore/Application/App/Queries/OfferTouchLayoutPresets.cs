using CrestCore.Application;

namespace CrestCore.Contracts;

/// Every starting layout for touch as this device would wear it, to draw before
/// one is chosen, and which the shown layout already is.
public sealed record OfferTouchLayoutPresets : Query<TouchLayoutPresetOffers> {
    #region Actions - Answering

    internal override TouchLayoutPresetOffers Answer(CrestApp app) => app.Device.TouchPresetOffers;

    #endregion
}
