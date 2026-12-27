using CrestCore.Application;

namespace CrestCore.Contracts;

/// Every starting bar on the edge this device's bar stands on, with what the
/// screen `Facts` describe shows of it, to draw before one is chosen, and
/// which the person's bar already is.
public sealed record OfferBarPresets(BarFacts Facts) : Query<BarPresetOffers> {
    #region Actions - Answering

    internal override BarPresetOffers Answer(CrestApp app) => app.Device.OfferedBarPresets(Facts);

    #endregion
}
