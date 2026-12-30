namespace CrestCore.Contracts;

#region Types

/// What a platform knows of the layout editor it draws, beyond how its
/// window draws the layout: the room down a side between two pieces, the line
/// the window's own buttons stand on, from the window's top, or null where it
/// shows none; the most pins any Space has, since every Space's pins stand in
/// their piece; how far one row of the pinned grid stands from the next and
/// the room between; how the grid fills its rows; how large a button the
/// address field holds is, and how far in from the field's end the first of
/// them stands; and how it draws the grip that moves a group.
public sealed record LayoutEditorFacts(
    double BlockGap, double? TitleLine, int MostPins, double PinnedPitch, double PinnedGap, LayoutPinRows PinRows, double HeldButton,
    double HeldInset, LayoutGripFacts Grip);

/// How a platform draws the grip that moves a group whole in the layout
/// editor, and what it keeps clear of there: how far past a piece's edge the
/// line of the ring round its plate runs, which the grip stands on; how thick
/// the grip is, the longest and shortest it draws, how far round it a press
/// takes it, and how far it keeps from the group's corners; how far within its
/// frame a piece draws its plate; how far either side of the ring's line the
/// grabber that sizes the group takes a press; how far along an edge of the
/// window and across it the handle there takes one, and how far across one at
/// a corner; and how large the badge that removes the group is, and how far
/// past its corner it reaches.
public sealed record LayoutGripFacts(
    double RingLine, double Thickness, double Length, double Least, double Reach, double Clearance, double PlateInset, double GrabberReach,
    double HandleLength, double HandleDepth, double CornerHandle, double Badge, double BadgeReach);

/// The window's edge a person drags in the editor: how deep it draws, as far
/// as the pointer has taken it, and `Stop`, the depth of the last stop it has
/// room for, which what stands down a side lays out at. A bar lays out the
/// rows its layout gives it.
public sealed record LayoutStretch(LayoutEdge Edge, double Reach, double Stop);

/// A button of a group, or one an address field holds, where the layout editor
/// draws it.
public sealed record StandingButton(Guid CellId, LayoutFrame Frame);

/// A piece where the layout editor draws it: how it stands there, whether
/// `InSide`, along a side of the window; `Reach`, the room its row or its
/// column spans, which a piece that grows fills; `Grid`, the columns of its
/// row or its side, and down a wide side the first of them it stands over,
/// counting from zero, and how many; how many of a bar's rows it stands in,
/// and whether it `SharesBar`, standing in one of a bar's two; how it sizes
/// there and how a person may size it; and the buttons of a group, or those an
/// address field draws, in order. One that is `IsFolded` has no room in its row, as room that holds nothing
/// gives way first, so it stands nowhere in sight.
public sealed record StandingPiece(
    Guid Id, LayoutFrame Frame, LayoutFrame Reach, LayoutForm Form, bool InSide, LayoutGrid Grid, int FirstColumn, int Columns, int Lines,
    bool SharesBar, LayoutPieceSizing Sizing, LayoutResizing Resizing, IReadOnlyList<StandingButton> Buttons, bool IsFolded);

/// A row where the layout editor draws it: in a side, its whole band from edge
/// to edge, and in a bar or a corner, the room its pieces stand in.
public sealed record StandingRow(Guid Id, LayoutFrame Frame);

/// Where the grip that moves the group `PieceId` whole draws in the layout
/// editor, clear of all that takes a press round it, and where a press takes
/// it: round it, and as far as the group's edge, so the pointer reaches it
/// without leaving the group. `Way` is the group and the grip with what lies
/// between them and a little round them, which the pointer crosses from one to
/// the other where the grip stands past the end of the group's edge.
public sealed record StandingGrip(Guid PieceId, LayoutFrame Frame, LayoutFrame HitFrame, LayoutFrame Way);

/// Where the grip that opens the window's edge along `Edge` stands while the
/// edge is closed: in the middle of the band round the editor's controls.
public sealed record StandingOpening(LayoutEdge Edge, LayoutFrame Frame);

#endregion

/// A layout as its editor shows it. `Window` is how the window's edges,
/// corners and page stand there: every edge on show, each with its own pieces
/// and rows, and both sides giving way in proportion in a window too narrow
/// for them. While an edge is dragged, its frame reaches as far as it does
/// and its form and columns are those of its stop. A side's depth is its own
/// width, or that stop, before it gives way. The sizes in it are those of a
/// window that draws the layout so. `Pieces` is every piece that stands in
/// it, in the sides, then the bars, then the corners of their own, and `Rows`
/// every row, in the same order. `Landing` is where the piece a person
/// carries stands in it: its own frame, or the room its buttons take in the
/// group they went in with; null where nothing is carried, or an address
/// field holds it. `Grips` is where the grip of each group in sight stands.
/// `Tray` is where the editor's own controls stand in the page's place, where
/// a piece put down leaves the layout, and `Openings` where each edge of the
/// window would have the grip that opens it.
public sealed record StandingLayout(
    WindowPlacement Window, IReadOnlyList<StandingPiece> Pieces, IReadOnlyList<StandingRow> Rows, LayoutFrame? Landing,
    IReadOnlyList<StandingGrip> Grips, LayoutFrame Tray, IReadOnlyList<StandingOpening> Openings);
