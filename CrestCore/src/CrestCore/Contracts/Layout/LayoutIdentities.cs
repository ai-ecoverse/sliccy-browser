namespace CrestCore.Contracts;

/// The identities a shown layout hands on to the pieces and rows of a layout
/// that replaces it, as a preset does: each piece takes the identity of the
/// first piece not yet taken that is the same part, a button as the person set
/// it, whether it now stands alone or in a group, and each row that of the row
/// its first piece stood in. What only moves stays the same piece, so a window
/// moves it to its new place rather than making it again.
internal sealed class LayoutIdentities {
    #region Variables

    /// The shown pieces that are each part, not yet taken, in order.
    private readonly Dictionary<LayoutPart, Queue<LayoutPiece>> pieces = [];

    /// The shown row each item stood in, by the item's identity.
    private readonly Dictionary<Guid, Guid> rows = [];

    /// The shown rows whose identities a row has taken.
    private readonly HashSet<Guid> takenRows = [];

    #endregion

    #region Constructors

    internal LayoutIdentities(DeviceLayout shown) {
        // A group stays the piece it is, wherever it goes.
        foreach (var piece in shown.Pieces().Where(piece => piece.Actions is not { IsGroup: true }))
            foreach (var part in piece.Parts) {
                if (!pieces.TryGetValue(part, out var kept)) pieces[part] = kept = new();
                kept.Enqueue(piece);
            }
        foreach (var row in shown.Descendants().OfType<LayoutRow>())
            foreach (var item in row.Items) rows.TryAdd(item.Id, row.Id);
    }

    #endregion

    #region Actions - Identifying

    /// The shown piece whose identity `piece` takes, or null where none is
    /// left that is the same part.
    internal LayoutPiece? Piece(LayoutPiece piece) => piece.Parts.Select(Piece).FirstOrDefault(shown => shown is not null);

    /// The shown piece, no group, that is `part`, or null where none is left.
    internal LayoutPiece? Piece(LayoutPart part) => pieces.TryGetValue(part, out var kept) && kept.TryDequeue(out var shown) ? shown : null;

    /// The identity `row` takes, its items already given theirs.
    internal Guid Row(LayoutRow row) =>
        row.Items.Count > 0 && rows.TryGetValue(row.Items[0].Id, out var id) && takenRows.Add(id) ? id : row.Id;

    #endregion
}
