using CrestCore.Application;

namespace CrestCore.Contracts;

/// Every house's crest as `Look` would wear it for its icon, in the Space's
/// own colors, in the order the icon picker shows them. It reads no state, so a
/// host may ask it without an app.
public sealed record LookStarterCrests(SpaceBranding Look) : StandaloneQuery<LookStarterCrestsAnswer> {
    #region Actions - Answering

    internal override LookStarterCrestsAnswer Answer(StandaloneContext context) =>
        new([.. SpaceHouse.All.Select(house => house.StarterCrest(Look))]);

    #endregion
}
