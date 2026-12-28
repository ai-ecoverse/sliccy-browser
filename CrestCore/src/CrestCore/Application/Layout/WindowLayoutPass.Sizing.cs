using CrestCore.Contracts;

namespace CrestCore.Application;

internal sealed partial class WindowLayoutPass {
    #region Actions - Sizing

    /// How each component of `edges`, of the corners' own rows and of the band
    /// for the window's own buttons sizes where it stands, and each button the
    /// address fields among them hold, the Site Controls `route` asks from
    /// included. The pinned tabs are left out: how far they reach is each
    /// Space's own.
    private IReadOnlyList<LayoutComponentSizing> Sizings(
        IReadOnlyList<LayoutEdgePlacement> edges, IReadOnlyList<LayoutCornerPlacement> corners, LayoutPiece? route) {
        List<LayoutComponentSizing> sizings = [];
        void Stand(IEnumerable<LayoutPiece> pieces, LayoutForm form, LayoutGridFacts grid, bool spansRows = false,
            bool sharesBar = false, bool inSide = false) {
            var where = new LayoutSizingFacts(form, IsHeld: false, grid, spansRows, sharesBar, inSide, InEditor: false, PinReach: null, facts.Drawing);
            // A held button stands across its field, wherever the field does.
            var held = where with { Form = LayoutForm.Row, IsHeld = true, InSide = false };
            foreach (var piece in pieces) {
                if (!piece.Kind.Role.StandsAsPins) sizings.Add(new(piece.Id, where, piece.Component.Sizing(where)));
                if (form.IsRail) continue;
                var asking = piece.Id == route?.Id ? piece.Component.AskingSiteControls : null;
                foreach (var button in (piece.Holds ?? []).Concat(asking is null ? [] : [asking]))
                    sizings.Add(new(button.Id, held, button.Standing().Component.Sizing(held)));
            }
        }
        foreach (var edge in edges) {
            var sharesBar = !edge.Edge.IsSide && edge.Rows.Count > 1;
            Stand(edge.Lead, edge.Form, edge.Grid, sharesBar: sharesBar);
            Stand([.. edge.Parts.Leading.Concat(edge.Parts.Trailing).SelectMany(item => item.Pieces())], edge.Form, edge.Grid, spansRows: true);
            foreach (var item in edge.Parts.Head.Concat(edge.Parts.Body).Concat(edge.Parts.Foot))
                Stand(item.Pieces(), item is LayoutRow && !edge.Form.IsRail ? LayoutForm.Row : edge.Form, edge.Grid, sharesBar: sharesBar,
                    inSide: edge.Edge.IsSide);
        }
        if (Band is { } band) Stand(band.Lead, LayoutForm.Row, BarGrid.Facts);
        foreach (var row in corners.Select(corner => corner.Row).OfType<LayoutRow>()) Stand(row.Pieces(), LayoutForm.Row, BarGrid.Facts);
        return sizings;
    }

    #endregion
}
