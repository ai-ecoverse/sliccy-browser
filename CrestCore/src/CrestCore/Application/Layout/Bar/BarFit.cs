using CrestCore.Contracts;

namespace CrestCore.Application;

/// What a screen shows of a bar, and the one place that adds up the room for
/// it. The site's name keeps its room, and the width left over makes places
/// for buttons. While more stand than there are places, one leaves: added
/// buttons first, then Reload, Forward and Back. It passes to the column
/// where that has a place. The bar the device keeps never changes for it.
internal sealed class BarFit {
    #region Static Variables

    /// The room the site's name keeps, which grows with the person's text.
    private const double NameWidth = 120;

    /// What the address takes around the site's name and what its ends hold.
    private const double AddressPadding = 20;

    /// How wide an end of the address stands with a button in it, and without.
    private const double HeldEndWidth = 44;
    private const double BareEndWidth = 16;

    /// How far apart the buttons beside the address start.
    private const double ButtonPitch = 46;

    #endregion

    #region Variables

    /// The bar as the device keeps it.
    private readonly BarLayout layout;
    private readonly BarFacts facts;

    /// The bar with only what the screen shows in it.
    private readonly BarLayout shown;

    /// What the width had no room for, in the order it left.
    private readonly List<BarPiece> gaveWay = [];

    /// What the screen shows, for the app to draw.
    internal BarFitted Fitted => new(shown.Edge, [.. shown.Row.TakeWhile(piece => piece != BarPiece.Address)],
        [.. shown.Row.SkipWhile(piece => piece != BarPiece.Address).Skip(1)], shown.Lead, shown.Trail, shown.Column, gaveWay,
        [.. BarPiece.All.Where(piece => !shown.Holds(piece))], Math.Max(0, Places - Standing), ColumnRoom - shown.Column.Count,
        shown.GlassStarts);

    /// How many buttons the column has places for.
    private int ColumnRoom => Math.Clamp(facts.ColumnRoom, 0, BarLayout.MaximumInColumn);

    /// How many places the width leaves for buttons, or the strip beside a
    /// phone on its side has.
    private int Places => facts.SideRoom ?? Math.Max(0, (int)Math.Floor((facts.RowWidth - AddressPadding - EndWidth(shown.Lead)
        - EndWidth(shown.Trail) - NameWidth * Math.Max(1, facts.TextScale) - facts.SplitRoom) / ButtonPitch));

    /// How many pieces take a place: the buttons beside the address, and in
    /// the strip of a phone on its side the address and what its ends hold too.
    private int Standing => facts.SideRoom is null
        ? shown.Row.Count - 1 : shown.Row.Count + (shown.Lead is null ? 0 : 1) + (shown.Trail is null ? 0 : 1);

    /// The piece that leaves next, or null where every one left stays. Of
    /// those that leave as soon as each other, the last in the row goes
    /// first, then the one that ends the address, then the one that starts it.
    private BarPiece? Leaving => new[] { shown.Lead, shown.Trail }.Concat(shown.Row).Reverse().OfType<BarPiece>()
        .Where(piece => piece.Leaves > 0).MinBy(piece => piece.Leaves);

    #endregion

    #region Constructors

    /// `layout` on the screen `facts` describe.
    public BarFit(BarLayout layout, BarFacts facts) {
        this.layout = layout.Settled();
        this.facts = facts;
        shown = this.layout with { Column = [.. this.layout.Column.Take(ColumnRoom)] };
        while (Standing > Places && Leaving is { } piece) {
            shown = shown.Without(piece);
            if (shown.Column.Count < ColumnRoom) shown = shown.PuttingInColumn(piece, before: null);
            gaveWay.Add(piece);
        }
    }

    #endregion

    #region Actions - Room

    /// Whether this bar, which an edit left by putting `piece` somewhere, has
    /// no room for that, where `before` is the bar until then: the screen
    /// doesn't show the piece, or not where it was put, a button gives way
    /// that didn't, or the column takes one more than it has a place for.
    internal bool HasNoRoom(BarPiece piece, BarFit before) =>
        !shown.Holds(piece) || gaveWay.Contains(piece) || gaveWay.Count > before.gaveWay.Count
        || (layout.Column.Count > before.layout.Column.Count
            && before.shown.Column.Count(standing => standing != piece) >= ColumnRoom);

    #endregion

    #region Actions - Support

    private static double EndWidth(BarPiece? held) => held is null ? BareEndWidth : HeldEndWidth;

    #endregion
}
