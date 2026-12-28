using CrestCore.Application;

namespace CrestCore.Contracts;

/// The hue of the spectrum `Color` lies nearest, which names a color a person
/// can't see, as a well whose colors stand apart is read aloud. It reads no
/// state, so a host may ask it without an app.
public sealed record NearestHue(BrandColor Color) : StandaloneQuery<NamedHue> {
    #region Actions - Answering

    internal override NamedHue Answer(StandaloneContext context) => new(SpectrumHue.Nearest(Color));

    #endregion
}

/// The hue that names a color, or none for one with no hue to speak of, which
/// goes by `ColorEditorLabel.Gray`.
public sealed record NamedHue(SpectrumHue? Hue);
