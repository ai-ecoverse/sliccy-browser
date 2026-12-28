using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Look` in the look `Setup` gives the Spaces setup makes, for previewing it
/// before any Space wears it. It reads no state, so a host may ask it without
/// an app.
public sealed record LookInSetup(SpaceBranding Look, SetupLook Setup) : StandaloneQuery<SpaceBranding> {
    #region Actions - Answering

    internal override SpaceBranding Answer(StandaloneContext context) => Setup.Applying(Look);

    #endregion
}
