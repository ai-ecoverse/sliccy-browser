namespace CrestCore.Contracts;

/// What a screen has room for, as the app sizes it. `RowWidth` is the bar's
/// width between its margins, less what the system keeps at that edge.
/// `TextScale` is 1 at the standard text size, and `SplitRoom` is what the
/// bubbles of the split's other pages take. `ColumnRoom` counts the places in
/// the system's column, 0 where there is none. `SideRoom` counts the places
/// in the strip beside the page of a phone on its side, the address among
/// them, and is null for any other bar.
public sealed record BarFacts(double RowWidth, double TextScale = 1, double SplitRoom = 0, int ColumnRoom = 0, int? SideRoom = null);

/// What a screen shows of a bar: the pieces `Before` and `After` the address,
/// the one at each of its ends, and those in the column. `GaveWay` holds what
/// the width had no room for, in the order it left; the column shows it where
/// it has a place. `Unplaced` holds every piece this screen shows nowhere,
/// which the editor offers. `FreeInRow` and `FreeInColumn` count the places
/// left for more. `ColumnStarts` holds the buttons of the column that begin a
/// piece of its glass, which the ones after each share.
public sealed record BarFitted(BarEdge Edge, IReadOnlyList<BarPiece> Before, IReadOnlyList<BarPiece> After, BarPiece? Lead,
    BarPiece? Trail, IReadOnlyList<BarPiece> Column, IReadOnlyList<BarPiece> GaveWay, IReadOnlyList<BarPiece> Unplaced, int FreeInRow,
    int FreeInColumn, IReadOnlyList<BarPiece> ColumnStarts);
