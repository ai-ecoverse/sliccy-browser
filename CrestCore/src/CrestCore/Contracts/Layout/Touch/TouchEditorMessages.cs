namespace CrestCore.Contracts;

/// Where a window arranged by touch draws the piece, the held button or the
/// button of a group `Id`.
public sealed record TouchFrame(Guid Id, LayoutFrame Frame);

/// What a window arranged by touch tells the core of the editor it draws, as
/// only the platform measures what a piece holds. Every frame is counted from
/// the window's top and its leading side. `Window` is the whole window and
/// `Page` what the sides and the bars leave of it; `Tray` is where the pieces
/// not in the layout stand; `Column` is where the
/// system draws its column of buttons, on whichever side the device has it, or
/// null where it draws none; `Frames` are the pieces in sight, without one a
/// More menu holds or that never says where it is; and `ReadsRightToLeft`
/// turns the layout's own sides, its leading one the window's left, to where
/// the window reads from. The rest is how the pinned tabs stand: the most any
/// Space has, how far one row of their grid stands from the next and the room
/// between, and how the grid fills its rows.
public sealed record TouchEditorFacts(LayoutFrame Window, LayoutFrame Page, LayoutFrame Tray, LayoutFrame? Column, IReadOnlyList<TouchFrame> Frames,
    bool ReadsRightToLeft, int MostPins, double PinnedPitch, double PinnedGap, LayoutPinRows PinRows);

/// A layout as its editor shows it in a window arranged by touch: how the
/// window stands, and every piece and every row in it, in the sides, then the
/// bars, then the system's column. A piece that says no frame is folded away,
/// and a row whose pieces say none is left out.
public sealed record StandingTouchLayout(
    TouchWindowPlacement Window, IReadOnlyList<StandingPiece> Pieces, IReadOnlyList<StandingRow> Rows);

/// Where a piece carried by touch lands: at `Target` along `Edge`, which
/// leaves the layout as `Layout`, or nowhere. Over an edge that takes it
/// nowhere, `Problem` is the first rule that breaks.
public sealed record TouchLayoutAim(LayoutTarget? Target, LayoutEdge? Edge, DeviceLayout? Layout, LayoutProblem? Problem);
