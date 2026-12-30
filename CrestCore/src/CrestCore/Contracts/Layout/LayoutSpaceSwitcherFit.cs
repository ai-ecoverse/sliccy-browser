namespace CrestCore.Contracts;

/// How a rail's Space switcher stands its Spaces one above the other: each
/// in a `Cell` square, `Spacing` apart, `Shown` of them before the rest
/// scroll, the column `Height` tall, and its ends fading `Fade` while it
/// scrolls.
public sealed record LayoutSpaceColumn(int Shown, double Cell, double Spacing, double Height, double Fade);

/// What the platform draws a Space well with: each Space's segment
/// `SegmentWidth` wide at its usual size, the track `TrackPadding` round
/// them, and the person's sizing, `Sizing`, at `ChosenScale` where they
/// fixed one.
public sealed record LayoutSpaceWellFacts(double SegmentWidth, double TrackPadding, SpaceIconSizing Sizing, double ChosenScale);

/// How a Space well across a bar or a row stands its Spaces: in `Rows`
/// rows of `PerRow`, drawn `Scale` times their usual size, the well keeping
/// the height its Spaces stand at `LargestScale`.
public sealed record LayoutSpaceWellFit(int Rows, int PerRow, double Scale, double LargestScale);
