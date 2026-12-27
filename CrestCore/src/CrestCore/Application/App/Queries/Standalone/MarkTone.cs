using CrestCore.Application;

namespace CrestCore.Contracts;

/// The tone a glyph or a count reads in over the one solid color of its tile
/// or badge, `Over`: dark or light, whichever has the greater WCAG contrast.
/// Text over a color takes `ReadableTone`. It reads no state, so a host may
/// ask it without an app.
public sealed record MarkTone(BrandColor Over) : StandaloneQuery<SpaceTextTone> {
    #region Actions - Answering

    internal override SpaceTextTone Answer(StandaloneContext context) => Over.MarkTone;

    #endregion
}
