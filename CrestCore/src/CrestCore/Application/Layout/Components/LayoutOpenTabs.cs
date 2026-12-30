using CrestCore.Contracts;

namespace CrestCore.Application;

/// The Space's open tabs: a list down a side, a strip of chips across a bar,
/// which narrows and scrolls where its row runs out of room.
internal sealed class LayoutOpenTabs(LayoutPiece piece) : LayoutComponent(piece) {
    #region Static Variables

    /// The widest a tab's chip across a bar gets.
    private const double MaximumShare = 220;

    /// The narrowest a chip across a bar keeps its title at.
    private const double TitleShare = 60;

    /// The narrowest a chip across a bar gets, past which the strip
    /// scrolls: a chip with its favicon alone, a split's stacked icons and a
    /// narrow folder's symbol.
    internal const double LeastShare = 36;

    /// The widest a folder's heading across a bar gets with its name.
    internal const double FolderMaximumWidth = 160;

    /// How far a folder's band and a split's outline hold their chips in.
    internal const double BandInset = 2;

    #endregion

    #region Variables

    public override LayoutSqueeze Squeeze => LayoutSqueeze.Keeps;

    public override bool HasTitle => true;

    #endregion

    #region Actions - Standing Down a Side

    /// Down a wide side, as few rows as it may take while it grows.
    protected override double StandingHeight(bool inRail, int columns, LayoutColumnFacts facts) =>
        inRail ? base.StandingHeight(inRail, columns, facts) : LayoutPieceKind.Span(Math.Max(1, Kind.Side?.Minimum ?? 1));

    #endregion

    #region Actions - Resizing

    /// Down a wide side, it steps a tab row at a time, nothing between them.
    protected override LayoutSteps ColumnSteps(LayoutResizeFacts facts) => new(facts.TabRowPitch, 0, 0);

    protected override bool FollowsGrabberDown => true;

    #endregion

    #region Actions - Sharing a Bar's Room

    /// How `entries` share `room` across a bar: the widest equal share with
    /// titles, and once that falls under the least a chip keeps its title
    /// at, the widest share of favicons, never under the least a chip gets.
    internal static LayoutStripFit Fit(IReadOnlyList<LayoutStripEntry> entries, double room) {
        var shares = entries.Sum(entry => entry.Shares);
        if (shares == 0) return Fitted(entries, MaximumShare, showsTitles: true);
        var titled = (room - LayoutStripEntry.FixedWidth(entries, showsTitles: true)) / shares;
        if (titled >= TitleShare) return Fitted(entries, Math.Min(MaximumShare, Math.Floor(titled)), showsTitles: true);
        var compact = (room - LayoutStripEntry.FixedWidth(entries, showsTitles: false)) / shares;
        return Fitted(entries, Math.Max(LeastShare, Math.Min(TitleShare - 1, Math.Floor(compact))), showsTitles: false);
    }

    private static LayoutStripFit Fitted(IReadOnlyList<LayoutStripEntry> entries, double share, bool showsTitles) =>
        new(share, showsTitles, LeastShare, BandInset, [.. entries.SelectMany(entry => entry.Headings(showsTitles))]);

    #endregion

    #region Actions - Settings

    /// Whether it stands under the Space's title down a wide side.
    public override IEnumerable<LayoutPieceRow> Settings(DescribedPiece piece) => piece.StandsInColumn
        ? [piece.Switch(LayoutPieceSetting.HidesTitle, Piece.HidesTitle, new HideLayoutTitle(Piece.Id, !Piece.HidesTitle))] : [];

    #endregion
}
