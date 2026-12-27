using CrestCore.Application;

namespace CrestCore.Contracts;

/// One change an editor makes to the bar, by name: the core makes it to the
/// bar it holds, with what the width hid still in its place. So a place in
/// the row or the column is named by the piece that follows it, never by a
/// number, which would count only what the editor shows. Each edit makes its
/// change itself.
[ContractUnion]
public abstract record BarEdit {
    #region Variables

    /// The piece the edit puts somewhere, which needs room there, or null for
    /// an edit that always has room.
    internal virtual BarPiece? Placed => null;

    #endregion

    #region Abstract Methods

    /// `layout` with this edit made on the screen `facts` describe, or on any
    /// screen where they are null.
    internal abstract BarLayout Applied(BarLayout layout, BarFacts? facts);

    #endregion

    #region Actions - Trying

    /// `layout` with this edit made, and whether the screen `facts` describe
    /// has no room for it. Where they are null, no one asks for room.
    internal BarEdited Tried(BarLayout layout, BarFacts? facts) {
        var edited = Applied(layout, facts).Settled();
        return new(edited, facts is not null && Placed is { } piece && new BarFit(edited, facts).HasNoRoom(piece, new(layout, facts)));
    }

    #endregion
}

/// `Piece` taken from wherever it stands and put in the row before `Before`,
/// or at the row's end where that is null.
public sealed record PutInRow(BarPiece Piece, BarPiece? Before) : BarEdit {
    internal override BarPiece? Placed => Piece;

    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) =>
        Piece == Before ? layout : layout.PuttingInRow(Piece, Before);
}

/// `Piece` put at the `End` of the address. A piece that stood there goes
/// where the new one came from, which is out of the bar where the new one
/// stood nowhere.
public sealed record PutInAddress(BarPiece Piece, BarAddressEnd End) : BarEdit {
    internal override BarPiece? Placed => Piece;

    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) => Piece.StaysInRow || End.Held(layout) == Piece
        ? layout : End.Holding(layout.Replacing(Piece, End.Held(layout)), Piece);
}

/// `Piece` taken from wherever it stands and put in the column before
/// `Before`, or at the column's end where that is null. It shares the glass
/// `Glass` says, or where that is null as many as before share each piece.
public sealed record PutInColumn(BarPiece Piece, BarPiece? Before, BarColumnGlass? Glass = null) : BarEdit {
    internal override BarPiece? Placed => Piece;

    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) =>
        Piece.StaysInRow || Piece == Before ? layout : layout.PuttingInColumn(Piece, Before, Glass);
}

/// `Piece` taken out of the bar and its column. The address stays.
public sealed record TakeOutOfBar(BarPiece Piece) : BarEdit {
    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) => Piece.StaysInRow ? layout : layout.Without(Piece);
}

/// The bar on `Edge`.
public sealed record MoveBar(BarEdge Edge) : BarEdit {
    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) => layout with { Edge = Edge };
}

/// `Piece` where a new button goes, as a tap on it in the editor adds it:
/// before Tabs where that follows the address, or else at the row's end, and
/// at the column's end where the row has no room.
public sealed record AddToBar(BarPiece Piece) : BarEdit {
    internal override BarPiece? Placed => Piece;

    internal override BarLayout Applied(BarLayout layout, BarFacts? facts) {
        if (Piece.StaysInRow) return layout;
        var inRow = new PutInRow(Piece, layout.NewcomersPlace).Tried(layout, facts);
        return inRow.IsFull ? new PutInColumn(Piece, Before: null).Applied(layout, facts) : inRow.Layout;
    }
}
