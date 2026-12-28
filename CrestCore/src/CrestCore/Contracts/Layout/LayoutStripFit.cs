namespace CrestCore.Contracts;

/// How the open tabs across a bar share its room: each tab's chip `Share`
/// wide, with its title while `ShowsTitles`; a chip with its favicon alone,
/// a split's stacked icons and a narrow folder's symbol `Least` wide; a
/// folder's band and a split's outline holding their chips `BandInset` in;
/// and each folder's heading as wide as `Headings` says.
public sealed record LayoutStripFit(
    double Share, bool ShowsTitles, double Least, double BandInset, IReadOnlyList<LayoutStripHeading> Headings);

/// How wide the heading of the folder `FolderId` draws in the strip.
public sealed record LayoutStripHeading(Guid FolderId, double Width);
