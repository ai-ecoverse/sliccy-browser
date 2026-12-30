namespace CrestCore.Contracts;

#region Rows

/// What the layout editor shows of a piece a person picked: its settings, in
/// order, and how many pins it holds, null where it holds none or grows to
/// hold them all.
public sealed record LayoutPieceDescription(IReadOnlyList<LayoutPieceRow> Rows, LayoutPinsHeld? PinsHeld);

/// One setting of a piece, and the control that shows and changes it.
public sealed record LayoutPieceRow(LayoutPieceSetting Setting, LayoutPieceControl Control);

/// How many pins a piece has room for, and whether a larger size than it
/// stands at has room for more.
public sealed record LayoutPinsHeld(int Count, bool HoldsMoreLarger);

#endregion

#region Controls

/// How a setting of a piece shows and changes. Every change is what a person
/// does by it, sent as it comes, in order: an edit of the layout the
/// description was made of, or a choice of how Crest looks on this device.
[ContractUnion(HasVisitor = true)]
public abstract record LayoutPieceControl;

/// A switch that is on or off, and what turning it the other way does.
public sealed record LayoutSwitchControl(bool IsOn, IReadOnlyList<Intent> Toggle) : LayoutPieceControl;

/// A choice among a few options side by side. `Readout` is what the chosen
/// one reads as beside the setting's name, where it says more there;
/// `Amount`, a number set under it while the chosen option leaves one to; and
/// `Beside`, for a share of a side's room, the piece it is shared with.
public sealed record LayoutChoiceControl(IReadOnlyList<LayoutPieceOption> Options, SettingsText? Readout = null,
    LayoutNumberControl? Amount = null, LayoutPieceKind? Beside = null) : LayoutPieceControl;

/// `Number`, now `Value`, set with a slider over its range and called what
/// `Setting` is.
public sealed record LayoutNumberControl(LayoutPieceSetting Setting, AppearanceNumber Number, double Value) : LayoutPieceControl;

/// The size of a piece as cells, `Across` by `Down` of them, of which it
/// takes `TakenAcross` by `TakenDown`. `Columns` and `Rows` are the sizes it
/// may take each way, null where that way has one; `StandsColumns` and
/// `StandsRows` are what it stands at, null where it has no such size; and it
/// `Grows` where the room left decides instead. One that `IsRun` has one
/// length, along a bar's row or down a rail, which its cells show across.
public sealed record LayoutSizeControl(LayoutUnitRange Across, LayoutUnitRange Down, int TakenAcross, int TakenDown,
    LayoutUnitRange? Columns, LayoutUnitRange? Rows, int? StandsColumns, int? StandsRows, bool Grows, bool IsRun) : LayoutPieceControl;

/// The buttons a group holds, the one `Picked` among them, and whether that
/// one leaves its row while it can't run, null where it always stands.
public sealed record LayoutGroupButtonsControl(Guid? Picked, LayoutSwitchControl? Hiding) : LayoutPieceControl;

/// The ways a group's buttons may share its room; none where there is one.
public sealed record LayoutArrangementControl(IReadOnlyList<LayoutSplitOffer> Offers) : LayoutPieceControl;

/// The actions that may join the piece's buttons.
public sealed record LayoutJoiningControl : LayoutPieceControl;

/// The buttons an address field holds at one end, its start where they
/// `Lead`, and the actions it may take there.
public sealed record LayoutFieldButtonsControl(bool Lead, IReadOnlyList<LayoutHeldButton> Buttons) : LayoutPieceControl;

/// One option of a choice: its title, whether it is the one chosen now, and
/// what choosing it does.
public sealed record LayoutPieceOption(SettingsText Title, bool IsSelected, IReadOnlyList<Intent> Choose);

/// A run of whole units, from `Least` to `Most`.
public sealed record LayoutUnitRange(int Least, int Most);

#endregion
