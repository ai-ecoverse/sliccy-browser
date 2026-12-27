using CrestCore.Contracts;

namespace CrestCore.Application;

/// Fits a row's pieces along the room it has. Room that holds nothing goes
/// first, the last first; then pieces fold away in their own order, those
/// the row's More menu offers before those it drops, from the row's end, and
/// whatever the window keeps in view never folds. A piece that folded comes
/// back once a wider one that folded after it leaves it room. What is left
/// narrows, each
/// piece giving up room in proportion to what it may give, one that shows
/// either whole or as a button only once the others can give no more, or else
/// those that grow share the spare room by weight.
internal sealed class LayoutRowFit {
    #region Types

    /// A piece of the row with the widths it stands at.
    public sealed record Entry(LayoutComponent Component, double Least, double Full, bool Grows, double Whole = 0) {
        /// Whether it has anything to show: room it takes or grows into.
        public bool Shows => Full > 0 || Grows;

        /// Whether it stands whole or as a button, and nothing between.
        public bool Steps => Whole > Least && (Grows || Whole <= Full + Tolerance);

        /// It while it stands whole, which it narrows to and no further. One
        /// that grows starts from there.
        public Entry StandingWhole => !Steps ? this
            : Grows ? this with { Least = Whole, Full = Whole }
            : this with { Least = Math.Min(Whole, Full) };

        /// It as a button, which takes a button's room and leaves the rest,
        /// however it grows while whole.
        public Entry AsButton => this with { Full = Least, Grows = false, Whole = 0 };
    }

    #endregion

    #region Static Variables

    /// How far past the room the row may run before anything gives way,
    /// for rounding.
    private const double Tolerance = 0.5;

    #endregion

    #region Variables

    private readonly IReadOnlyList<Entry> entries;
    private readonly double gap;
    private readonly bool folds;
    private readonly double more;
    private readonly Func<LayoutPiece, bool> keepsInView;
    private readonly bool keepsInReach;

    #endregion

    #region Constructors

    /// A fit of `entries`, `gap` apart, that folds pieces away where `folds`
    /// into a More menu `more` wide, never those `keepsInView` keeps, and
    /// where `keepsInReach`, as the layout editor keeps every piece in
    /// reach, narrows a row that holds more than fits even at every piece's
    /// least until it fits.
    public LayoutRowFit(IReadOnlyList<Entry> entries, double gap, bool folds, double more, Func<LayoutPiece, bool> keepsInView,
        bool keepsInReach = false) {
        this.entries = entries;
        this.gap = gap;
        this.folds = folds;
        this.more = more;
        this.keepsInView = keepsInView;
        this.keepsInReach = keepsInReach;
    }

    #endregion

    #region Actions - Fitting

    /// Where each piece stands along `width`, and the widths between which
    /// the same pieces fold.
    public LayoutRowPlacement Fit(double width) {
        var shown = Enumerable.Range(0, entries.Count).Where(index => entries[index].Shows).ToList();
        var folded = new List<int>();
        var showsMore = false;
        double LeastNeeded() => shown.Sum(index => entries[index].Least) + (showsMore ? more : 0)
            + Math.Max(0, shown.Count + (showsMore ? 1 : 0) - 1) * gap;
        // The widths between which the same pieces give way: from what the row
        // still needs, to the least it needed each time it had to give more.
        var (least, most) = (0.0, double.PositiveInfinity);
        bool Fits() {
            var needed = LeastNeeded();
            var fits = needed <= width + Tolerance;
            if (fits) least = Math.Max(0, needed - Tolerance);
            else most = Math.Min(most, needed - Tolerance);
            return fits;
        }
        foreach (var index in shown.Where(index => entries[index].Component.Squeeze.VanishesFirst).Reverse().ToList()) {
            if (Fits()) break;
            shown.Remove(index);
        }
        void Fold(int index) {
            shown.Remove(index);
            folded.Add(index);
            showsMore = folded.Any(piece => entries[piece].Component.OffersMenuRow);
        }
        void Unfold(int index) {
            folded.Remove(index);
            shown.Add(index);
            showsMore = folded.Any(piece => entries[piece].Component.OffersMenuRow);
        }
        foreach (var index in folds ? FoldOrder().Where(shown.Contains).ToList() : []) {
            if (Fits()) break;
            Fold(index);
        }
        // The last to fold is what made the rest fit, so it stays away.
        foreach (var index in folded.SkipLast(1).Reverse().ToList()) {
            Unfold(index);
            if (!Fits()) Fold(index);
        }
        var widths = Widths(shown, width - (showsMore ? more + gap : 0));
        if (keepsInReach) Keep(widths, width - Math.Max(0, shown.Count - 1) * gap);
        var spots = new List<LayoutRowSpot>();
        var x = 0.0;
        for (var index = 0; index < entries.Count; index++) {
            var id = entries[index].Component.Piece.Id;
            if (widths.TryGetValue(index, out var standing)) {
                spots.Add(new(id, x, standing, IsFolded: false, IsHidden: false));
                x += standing + gap;
            } else {
                var isFolded = folded.Contains(index);
                spots.Add(new(id, x, 0, isFolded, IsHidden: !isFolded));
            }
        }
        return new(spots, showsMore ? x : null, new(least, most, LeastSidebar: 0, MostSidebar: double.PositiveInfinity));
    }

    /// How wide each of the `shown` pieces stands along `width`: those that
    /// keep their width at it, given up in proportion to what each may give
    /// where the row runs short, and those that grow at their least and a
    /// share of the spare room by weight.
    private Dictionary<int, double> Widths(IReadOnlyList<int> shown, double width) {
        var entries = Stepped(shown, width);
        var growers = shown.Where(index => entries[index].Grows).ToList();
        var fixedWidth = shown.Where(index => !entries[index].Grows).Sum(index => entries[index].Full);
        var growersLeast = growers.Sum(index => entries[index].Least);
        var gaps = Math.Max(0, shown.Count - 1) * gap;
        var spare = Math.Max(0, width - fixedWidth - gaps - growersLeast);
        var weights = growers.Sum(index => Math.Max(1, entries[index].Component.Weight));
        var shortfall = Math.Max(0, fixedWidth + gaps + growersLeast - width);
        var slack = shown.Sum(index => entries[index].Full - entries[index].Least);
        var giving = slack > 0 ? Math.Min(1, shortfall / slack) : 0;
        return shown.ToDictionary(index => index, index => {
            var entry = entries[index];
            return entry.Grows
                ? entry.Least + spare * Math.Max(1, entry.Component.Weight) / weights
                : entry.Full - (entry.Full - entry.Least) * giving;
        });
    }

    /// The row's pieces as they stand along `width`: those that step stay
    /// whole while the rest can narrow enough for them, and past that become
    /// buttons, the widest first, until the row fits.
    private List<Entry> Stepped(IReadOnlyList<int> shown, double width) {
        var standing = entries.Select(entry => entry.StandingWhole).ToList();
        var gaps = Math.Max(0, shown.Count - 1) * gap;
        foreach (var index in shown.Where(index => entries[index].Steps).OrderByDescending(index => entries[index].Whole)) {
            if (shown.Sum(each => standing[each].Least) + gaps <= width + Tolerance) break;
            standing[index] = entries[index].AsButton;
        }
        return standing;
    }

    /// Keeps `widths` within `room` where the row holds more than fits even
    /// at every piece's least: each piece that isn't a control gives way to
    /// a cell, in proportion to what it may give, then every piece evenly but
    /// those that keep their width.
    private void Keep(Dictionary<int, double> widths, double room) {
        var over = widths.Values.Sum() - room;
        if (over <= Tolerance) return;
        var gives = widths.ToDictionary(pair => pair.Key, pair =>
            entries[pair.Key].Component.Kind.IsControl ? 0 : Math.Max(0, pair.Value - LayoutPieceKind.UnitPoints));
        var total = gives.Values.Sum();
        if (total > 0) {
            var ratio = Math.Min(1, over / total);
            foreach (var index in gives.Keys) widths[index] -= gives[index] * ratio;
            over -= total * ratio;
        }
        if (over <= Tolerance) return;
        var narrowing = widths.Keys.Where(index => !entries[index].Component.Squeeze.KeepsWidth).ToList();
        var kept = widths.Values.Sum() - narrowing.Sum(index => widths[index]);
        var scale = Math.Max(0, room - kept) / Math.Max(1, narrowing.Sum(index => widths[index]));
        foreach (var index in narrowing) widths[index] *= scale;
    }

    /// The order the row folds its pieces in: their own order, then those
    /// its More menu offers, then the rest, each from the row's end.
    private IEnumerable<int> FoldOrder() =>
        Enumerable.Range(0, entries.Count)
            .Where(index => entries[index].Shows && !keepsInView(entries[index].Component.Piece))
            .OrderBy(index => Rank(entries[index].Component))
            .ThenByDescending(index => index);

    private static int Rank(LayoutComponent component) =>
        component.FoldPriority > 0 ? component.FoldPriority : component.OffersMenuRow ? int.MaxValue - 1 : int.MaxValue;

    #endregion
}
