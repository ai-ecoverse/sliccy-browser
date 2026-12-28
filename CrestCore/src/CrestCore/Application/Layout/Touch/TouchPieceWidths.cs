using CrestCore.Contracts;

namespace CrestCore.Application;

/// How wide a kind of piece stands in the wide touch window: across a bar,
/// where a piece may size to what the window holds, and in a row down a side,
/// where only its least width matters.
internal sealed class TouchPieceWidths {
    #region Types

    /// How wide a piece stands across a bar: its least, its full, and whether it
    /// grows into the room the others leave.
    public sealed record Across(double Least, double Full, bool Grows = false);

    #endregion

    #region Static Variables

    /// A button.
    public static readonly TouchPieceWidths Button = new(TouchLayoutSizes.Button, _ => new(TouchLayoutSizes.Button, TouchLayoutSizes.Button));

    /// A field or a strip, which fills its bar.
    public static readonly TouchPieceWidths Field =
        new(TouchLayoutSizes.Field, _ => new(TouchLayoutSizes.Field, TouchLayoutSizes.Field, Grows: true));

    /// A run of pinned tabs, as long as the Space has pins.
    public static readonly TouchPieceWidths Pins = new(TouchLayoutSizes.Button,
        facts => new(facts.PinnedTabs * TouchLayoutSizes.Pin, facts.PinnedTabs * TouchLayoutSizes.Pin));

    /// Every Space side by side, or a button's width of them where a bar is
    /// tight.
    public static readonly TouchPieceWidths Spaces = new(TouchLayoutSizes.Button,
        facts => new(TouchLayoutSizes.Button, Math.Clamp(facts.Spaces, 1, TouchLayoutSizes.SpacesInBar) * TouchLayoutSizes.Button));

    /// What plays, or a button of it where a bar is tight, and nothing while
    /// nothing plays.
    public static readonly TouchPieceWidths Media = new(TouchLayoutSizes.Button,
        facts => facts.PlaysMedia ? new(TouchLayoutSizes.Button, TouchLayoutSizes.Media) : new(0, 0));

    /// Room between pieces, which counts for nothing.
    public static readonly TouchPieceWidths Room = new(0, _ => new(0, 0, Grows: true));

    #endregion

    #region Variables

    /// The least it takes in a row down a side, or zero for room that counts
    /// for nothing there.
    public double InSide { get; }

    /// How wide it stands across a bar of the window its facts describe.
    public Func<TouchWindowFacts, Across> InBar { get; }

    #endregion

    #region Constructors

    private TouchPieceWidths(double inSide, Func<TouchWindowFacts, Across> inBar) {
        InSide = inSide;
        InBar = inBar;
    }

    #endregion
}
