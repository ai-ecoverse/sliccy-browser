using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a folder, group or split in `Color` is inked in: its title where the person tints titles, over
/// content whose own text reads `Window`, and the glyph on its drawn face. It reads no state, so a host may
/// ask it without an app.
public sealed record FolderInk(BrandColor Color, SpaceTextTone Window) : StandaloneQuery<FolderInkPaint> {
    #region Static Variables

    /// How strongly the white highlight lies over the front face of a drawn folder.
    private const double FaceHighlight = 0.12;

    /// How far a tinted title moves from the face's color to stand apart from the tinted surface: toward
    /// white over a dark ground, and toward black over a light one.
    private const double TitleLift = 0.27;
    private const double TitleShade = 0.32;

    #endregion

    #region Variables

    /// The front face's color with its highlight laid over it, a translucent color's too.
    private BrandColor Face {
        get {
            double under = Color.Alpha * (1 - FaceHighlight);
            double alpha = under + FaceHighlight;
            double Channel(double value) => (value * under + FaceHighlight) / alpha;
            return new(Channel(Color.Red), Channel(Color.Green), Channel(Color.Blue), alpha);
        }
    }

    /// The face's hue, moved apart from the tinted surface the title stands on.
    private BrandColor Title {
        get {
            double contrast = Window.ReadsLight ? TitleLift : TitleShade;
            double lift = contrast * Window.TextLevel;
            var face = Face;
            double Channel(double value) => value * (1 - contrast) + lift;
            return new(Channel(face.Red), Channel(face.Green), Channel(face.Blue), face.Alpha);
        }
    }

    #endregion

    #region Actions - Answering

    internal override FolderInkPaint Answer(StandaloneContext context) => new(Title, Color.TextTone, FaceHighlight);

    #endregion
}
