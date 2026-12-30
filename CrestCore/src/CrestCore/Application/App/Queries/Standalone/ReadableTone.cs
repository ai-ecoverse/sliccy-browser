using CrestCore.Application;

namespace CrestCore.Contracts;

/// The tone text and marks read best in over one solid color, `Over`, such
/// as a button's fill or a folder's tint, measured as a Space's own text is
/// over its sidebar. It reads no state, so a host may ask it without an app.
public sealed record ReadableTone(BrandColor Over) : StandaloneQuery<SpaceTextTone> {
    #region Actions - Answering

    internal override SpaceTextTone Answer(StandaloneContext context) => Over.TextTone;

    #endregion
}
