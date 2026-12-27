using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// Where an item stands while the layout is checked: its edge, whether it
/// stands alone in a side's column (rather than in a bar or a row), and
/// whether that side draws as a rail.
internal sealed record LayoutPlace(LayoutEdge Edge, bool InSideColumn, bool InRail, bool InRow);

/// A button the address field holds at one of its ends, which runs `Command`:
/// at its start, before the lock, when it `Leads`, or else at its end, after
/// the address. One that `ShowsOnHover` floats over the address while the
/// pointer is over the field, as a tab's close button floats over its title;
/// any other keeps its room at the field's edge. One that `Hides` leaves the
/// field while its command can't run, as it does standing on its own.
public sealed record LayoutHeldButton(Guid Id, BrowserCommand Command, bool Leads, bool ShowsOnHover, bool Hides = false) {
    #region Actions - Standing

    /// The button as a piece of its own, outside the field.
    internal LayoutPiece Standing() => LayoutPiece.Running(Id, Command, Hides);

    #endregion
}

#endregion

/// One thing a region holds: a piece, a button row of pieces, or an item a
/// later build added that this build keeps without reading. Each platform
/// draws every case through its visitor, so a case added here fails to compile
/// until each platform draws it.
[ContractUnion(HasVisitor = true)]
public abstract record LayoutItem(Guid Id) {
    #region Abstract Methods

    /// The first rule this item breaks standing at `place`, counting every
    /// part it holds into `parts` and every identity into `identities`, or
    /// null when it breaks none.
    internal abstract LayoutProblem? Problem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities);

    /// This item without the rows it holds that hold nothing, or null when it
    /// is itself such a row. A conditional piece or a kept item is something.
    internal abstract LayoutItem? Pruned();

    /// This item with each piece it is or holds as `revise` makes it, without
    /// those it answers null for, or null when it is itself such a piece.
    internal abstract LayoutItem? Revised(Func<LayoutPiece, LayoutPiece?> revise);

    /// This item with whatever `make` puts in the place of each piece it is
    /// or holds, in order.
    internal abstract IEnumerable<LayoutItem> Replaced(Func<LayoutPiece, IEnumerable<LayoutPiece>> make);

    /// Every piece this item is or holds, in order.
    internal abstract IEnumerable<LayoutPiece> Pieces();

    /// This item, and every item it holds, with the identities `identities`
    /// hands on from the layout it replaces.
    internal abstract LayoutItem Identified(LayoutIdentities identities);

    #endregion

    #region Actions - Contents

    /// `items`, each as `Revised` makes it.
    internal static IReadOnlyList<LayoutItem> Revised(IReadOnlyList<LayoutItem> items, Func<LayoutPiece, LayoutPiece?> revise) =>
        [.. items.Select(item => item.Revised(revise)).OfType<LayoutItem>()];

    /// This item and every item it holds with no identities, as two layouts
    /// compare by what they hold. A kept item is known by its identity alone.
    internal virtual LayoutItem Anonymous() => this;

    /// This item and every item it holds, in order.
    internal virtual IEnumerable<LayoutItem> Descendants() => [this];

    /// Whether the item is what starts the window's top edge: the window's
    /// own buttons, or Crest's menu where the layout holds none of those.
    internal bool LeadsWindow => this is LayoutPiece { Kind.KeepsWindowCorner: true };

    #endregion
}

/// A placed piece: its kind, the units it takes along its region, and whether
/// it grows into the room its region has left, ignoring `Units`. Down a wide
/// side, `Breadth` is how many of the side's columns it takes across, so
/// pieces narrower than the side stand beside one another, or zero for the
/// width it is left; along a bar, it is the rows it takes down, zero for its
/// own row or both rows of a two-row bar for a piece with that form; `Weight` is its share of the room beside the other
/// pieces that grow with it. A piece of actions counts its `Units` in its row's columns. `Holds` is the buttons a piece that holds them
/// carries, the address field's, in order; null leaves it today's: the Site
/// Controls at its end, unless they stand on their own. `Lead` is how many
/// of a wide side's columns it leaves empty before it in its line, so it
/// keeps the place it was sized or moved to, and one that `StartsLine`
/// stands on a line of its own there where it would fit on the one before.
/// The open tabs that `HidesTitle` stand down a wide side without the shown
/// Space's title over them. The pinned extensions that `KeepsRoom` hold the
/// room of their whole size in every Space that pins any, where others stand
/// only as large as the Space's pins, and those that `LimitsPins`, since the
/// person sized them, show no more than their size holds. `IconSize` is how
/// large a way between Spaces draws their icons, or null for its own size.
/// `Actions` is what a piece of actions runs, and null for any other. One a
/// person sized by touch `IsSized`: any other stands as large as what it holds
/// there, whatever its `Units`.
public sealed record LayoutPiece(Guid Id, LayoutPieceKind Kind, int Units, bool Grows, int Breadth = 0, int Weight = 1,
    IReadOnlyList<LayoutHeldButton>? Holds = null, int Lead = 0, bool StartsLine = false,
    bool HidesTitle = false, bool KeepsRoom = false, bool LimitsPins = false,
    LayoutIconSize? IconSize = null, LayoutActions? Actions = null, bool IsSized = false) : LayoutItem(Id) {
    #region Static Variables

    /// The most units any piece is held to, whatever its kind.
    internal const int MaximumUnits = 64;

    /// The most of a side's columns any piece takes across.
    internal const int MaximumBreadth = 12;

    /// The largest share a growing piece takes beside one taking the least:
    /// three to one, three quarters of their room.
    internal const int MaximumWeight = 3;

    #endregion

    #region Variables

    /// What the piece is to its layout, which holds each part once unless its
    /// kind allows many. A button whose command a later build added is no part
    /// this build can tell from another.
    internal IEnumerable<LayoutPart> Parts =>
        Actions is null ? [new(Kind)] : Actions.Cells.Select(cell => cell.Command).OfType<BrowserCommand>().Select(LayoutPart.Of);

    /// Every button the piece is or holds that this build can run, by the
    /// identity a window finds it by: the piece's own for a plain button, and
    /// each button's in a group.
    internal IEnumerable<(Guid Id, BrowserCommand Command)> Buttons {
        get {
            foreach (var cell in Actions?.Cells ?? [])
                if (cell.Command is { } command) yield return (ButtonId(cell), command);
            foreach (var held in Holds ?? []) yield return (held.Id, held.Command);
        }
    }

    /// Whether the piece is a group of buttons with none in it, which only the
    /// editor shows.
    internal bool HoldsNothing => Actions is { Cells.Count: 0 };

    /// Whether the piece is or holds in its group the Site Controls, which a
    /// page's prompts ask from wherever they stand.
    internal bool IsSiteControls => Actions?.Cells.Any(cell => cell.IsSiteControls) == true;

    /// What a page's prompts ask from where they ask from this piece: its
    /// Site Controls where it stands with others in a group, or else the
    /// piece itself.
    internal Guid AskingId => Actions?.Cells.FirstOrDefault(cell => cell.IsSiteControls) is { } asking ? ButtonId(asking) : Id;

    #endregion

    #region Actions - Making

    /// A piece of `kind` with no size a place allows, so wherever it lands it
    /// starts at that place's standard size. One of actions is an empty group.
    internal static LayoutPiece New(Guid id, LayoutPieceKind kind) =>
        new(id, kind, Units: 0, Grows: false, Actions: kind == LayoutPieceKind.Actions ? LayoutActions.EmptyGroup : null);

    /// A button that runs `command`, standing on its own.
    internal static LayoutPiece Running(Guid id, BrowserCommand command, bool hides = false) =>
        Running(id, new LayoutActionCell(LayoutFixedIds.Cell(id), command, hides));

    /// The button `cell` standing on its own.
    internal static LayoutPiece Running(Guid id, LayoutActionCell cell) =>
        new(id, LayoutPieceKind.Actions, Units: 1, Grows: false, Actions: LayoutActions.Alone(cell));

    /// The buttons that run `commands` in one group, divided as `split` says,
    /// as a person makes one by putting a button on another: what is left of
    /// it is a plain button once one is.
    internal static LayoutPiece Grouping(Guid id, LayoutSplit split, params BrowserCommand[] commands) =>
        New(id, LayoutPieceKind.Actions).Grouping(new(split, [.. commands.Select(command => new LayoutActionCell(Guid.NewGuid(), command, Hides: false))]));

    /// The piece as a button an address field holds, at its start when
    /// `leads`, where it keeps its room; null for one a field can't hold, as
    /// it holds plain buttons only.
    internal LayoutHeldButton? Held(bool leads) =>
        Actions is { IsGroup: false, Cells: [{ Command: { } command } cell] } ? new(Id, command, leads, ShowsOnHover: false, cell.Hides) : null;

    /// The Site Controls the piece is or holds in its group, as an address
    /// field holds them at its end; null for a piece without them.
    internal LayoutHeldButton? HeldSiteControls => Actions?.Cells.FirstOrDefault(cell => cell.IsSiteControls) is { } site
        ? Running(ButtonId(site), site).Held(leads: false) : null;

    /// The identity a window finds the piece's button `cell` by.
    private Guid ButtonId(LayoutActionCell cell) => Actions is { IsGroup: true } ? cell.Id : Id;

    #endregion

    #region Actions - Grouping

    /// The piece holding `actions` instead: at the size it has while they
    /// divide it as they did, or else at the size they start at, and in both
    /// of a bar's rows only as a group.
    internal LayoutPiece Grouping(LayoutActions actions) {
        var grouped = this with { Actions = actions, Breadth = actions.IsGroup ? Breadth : 0 };
        return actions.Arrangement == Actions?.Arrangement ? grouped : grouped with { Units = actions.Arrangement.LeastColumns };
    }

    /// The piece without its button `id`, or null where nothing of it is left.
    internal LayoutPiece? Without(Guid id) => Actions?.Without(id) is { } kept ? Grouping(kept) : null;

    /// The piece without its buttons that are among `parts`, or null where
    /// nothing of it is left.
    internal LayoutPiece? Without(IReadOnlySet<LayoutPart> parts) => (Actions?.Cells ?? [])
        .Where(cell => cell.Command is { } command && parts.Contains(LayoutPart.Of(command)))
        .Aggregate((LayoutPiece?)this, (left, cell) => left?.Without(cell.Id));

    #endregion

    #region Actions - Checking

    internal override LayoutProblem? Problem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities) {
        if (!identities.Add(Id)) return LayoutProblem.RepeatedIdentity;
        if (Kind == LayoutPieceKind.Actions != Actions is not null) return LayoutProblem.NoForm;
        if (Actions?.Problem(identities) is { } broken) return broken;
        parts.AddRange(Parts);
        if (Component.HeldProblem(place, parts, identities) is { } held) return held;
        if (Units is < 1 or > MaximumUnits) return LayoutProblem.SizeOutOfRange;
        if (Weight is < 1 or > MaximumWeight) return LayoutProblem.SizeOutOfRange;
        if (Breadth != 0 && !BreadthFits(place)) return LayoutProblem.SizeOutOfRange;
        if (Lead != 0 && !LeadFits(place)) return LayoutProblem.SizeOutOfRange;
        if (StartsLine && !SharesLines(place)) return LayoutProblem.SizeOutOfRange;
        if (HidesTitle && !Component.HasTitle) return LayoutProblem.NoForm;
        if ((KeepsRoom || LimitsPins) && !Kind.Role.SizesToPins) return LayoutProblem.NoForm;
        if (IconSize is not null && !Component.DrawsSpaceIcons) return LayoutProblem.NoForm;
        if (place.InRail && !Kind.HasRailForm) return LayoutProblem.NoForm;
        if (Kind.IsControl) return place.InSideColumn ? LayoutProblem.ControlOutsideRow : Grows ? LayoutProblem.SizeOutOfRange : null;
        var span = !place.InSideColumn ? Component.AcrossSpan : place.InRail ? Kind.Rail : Kind.Side;
        if (span is null) return place.InSideColumn ? LayoutProblem.ControlOutsideRow : LayoutProblem.NoForm;
        return (Grows ? span.Grows : span.Holds(Units)) ? null : LayoutProblem.SizeOutOfRange;
    }

    /// Whether the piece's `Breadth` fits where it stands: as many of a
    /// side's columns as it narrows to or more, or both rows of a bar.
    private bool BreadthFits(LayoutPlace place) {
        if (place.InSideColumn) return Kind.SideColumns > 0 && Breadth >= Kind.SideColumns && Breadth <= MaximumBreadth;
        return place.InRow && !place.Edge.IsSide && Component.MaySpanBarRows && Breadth == LayoutEdge.MaximumBarRows;
    }

    /// Whether the piece's `Lead` fits where it stands: down a wide side's
    /// column, fewer columns than a side has.
    private bool LeadFits(LayoutPlace place) => SharesLines(place) && Lead is > 0 and < MaximumBreadth;

    /// Whether the piece stands where it may share its line with others:
    /// down a side's column, where its kind narrows.
    private bool SharesLines(LayoutPlace place) => place.InSideColumn && Kind.SideColumns > 0;

    /// The piece at the nearest size it may stand at `place`, without what
    /// it may not keep there.
    internal LayoutPiece Fitted(LayoutPlace place) {
        var span = !place.InSideColumn ? Component.AcrossSpan : place.InRail ? Kind.Rail : Kind.Side;
        var fitted = this with {
            Units = Kind.IsControl || span is null ? Component.FixedUnits : Math.Clamp(Units, span.Minimum, span.Maximum),
            Grows = Grows && !Kind.IsControl && span?.Grows == true,
            Weight = Math.Clamp(Weight, 1, MaximumWeight),
            Breadth = Breadth != 0 && !BreadthFits(place) ? 0 : Breadth,
            Lead = Lead != 0 && !LeadFits(place) ? 0 : Lead,
            StartsLine = StartsLine && SharesLines(place),
            HidesTitle = HidesTitle && Component.HasTitle,
            KeepsRoom = KeepsRoom && Kind.Role.SizesToPins,
            LimitsPins = LimitsPins && Kind.Role.SizesToPins,
            IconSize = Component.DrawsSpaceIcons ? IconSize : null,
            Actions = Actions?.Fitted()
        };
        return fitted.Component.HeldProblem(place, [], []) is null ? fitted : fitted with { Holds = null };
    }

    internal override LayoutItem Pruned() => this;

    internal override LayoutItem? Revised(Func<LayoutPiece, LayoutPiece?> revise) => revise(this);

    internal override IEnumerable<LayoutItem> Replaced(Func<LayoutPiece, IEnumerable<LayoutPiece>> make) => make(this);

    internal override IEnumerable<LayoutPiece> Pieces() => [this];

    internal override LayoutItem Anonymous() => this with {
        Id = Guid.Empty,
        Holds = Holds is null ? null : [.. Holds.Select(held => held with { Id = Guid.Empty })],
        Actions = Actions?.Anonymous()
    };

    /// The component this piece is, as its role makes it.
    internal LayoutComponent Component => LayoutComponent.Of(this);

    /// Whether the piece takes both rows of a two-row bar.
    internal bool SpansBarRows => Component.MaySpanBarRows && Breadth == LayoutEdge.MaximumBarRows;

    internal override LayoutItem Identified(LayoutIdentities identities) {
        if (Actions is not { IsGroup: true }) return identities.Piece(this) is { } shown ? this with { Id = shown.Id, Actions = shown.Actions } : this;
        // Buttons that stood alone join as they do by hand: each stays the
        // button it was, in the piece the first of them stood as.
        var alone = Actions.Cells.Select(cell => cell.Command is { } command ? identities.Piece(LayoutPart.Of(command)) : null).ToList();
        return this with {
            Id = alone.OfType<LayoutPiece>().FirstOrDefault()?.Id ?? Id,
            Actions = Actions with { Cells = [.. Actions.Cells.Zip(alone, (cell, piece) => piece?.Actions?.Cells[0] ?? cell)] }
        };
    }

    #endregion

    #region Actions - Equality

    public bool Equals(LayoutPiece? other) =>
        other is not null && Id == other.Id && Kind == other.Kind && Units == other.Units && Grows == other.Grows
        && Breadth == other.Breadth && Lead == other.Lead && StartsLine == other.StartsLine && Weight == other.Weight
        && HidesTitle == other.HidesTitle && KeepsRoom == other.KeepsRoom && LimitsPins == other.LimitsPins && IconSize == other.IconSize && IsSized == other.IsSized
        && Actions == other.Actions
        && (Holds is null) == (other.Holds is null)
        && (Holds is null || Holds.SequenceEqual(other.Holds!));

    public override int GetHashCode() => HashCode.Combine(Id, Kind, Units, Grows, Breadth, HashCode.Combine(Lead, StartsLine, HidesTitle, KeepsRoom, LimitsPins, IconSize),
        Weight, HashCode.Combine(Holds?.Count ?? -1, Actions));

    #endregion
}

/// A row of pieces across a side, as a bar holds: a button row. A bar's own
/// rows are rows too. A row holds pieces and kept items, never other rows.
public sealed record LayoutRow(Guid Id, IReadOnlyList<LayoutItem> Items) : LayoutItem(Id) {
    #region Static Variables

    /// The most items one row holds.
    internal const int MaximumItems = 12;

    #endregion

    #region Actions - Checking

    internal override LayoutProblem? Problem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities) {
        if (place.InRow) return LayoutProblem.NestedRow;
        if (!identities.Add(Id)) return LayoutProblem.RepeatedIdentity;
        if (Items.Count > MaximumItems) return LayoutProblem.TooManyPieces;
        var inside = place with { InSideColumn = false, InRow = true };
        foreach (var item in Items)
            if (item.Problem(inside, parts, identities) is { } problem) return problem;
        return null;
    }

    internal override LayoutItem? Pruned() => Items.Count == 0 ? null : this;

    internal override LayoutItem Revised(Func<LayoutPiece, LayoutPiece?> revise) => this with { Items = Revised(Items, revise) };

    internal override IEnumerable<LayoutItem> Replaced(Func<LayoutPiece, IEnumerable<LayoutPiece>> make) =>
        [this with { Items = [.. Items.SelectMany(item => item.Replaced(make))] }];

    internal override LayoutItem Anonymous() => this with { Id = Guid.Empty, Items = [.. Items.Select(item => item.Anonymous())] };

    internal override IEnumerable<LayoutPiece> Pieces() => Items.SelectMany(item => item.Pieces());

    internal override LayoutItem Identified(LayoutIdentities identities) {
        var row = this with { Items = [.. Items.Select(item => item.Identified(identities))] };
        return row with { Id = identities.Row(row) };
    }

    #endregion

    #region Actions - Contents

    /// The row with `item` after its last.
    internal LayoutRow With(LayoutItem item) => this with { Items = [.. Items, item] };

    /// Whether the row starts with what starts the window's top edge.
    internal bool StartsWithWindowLead => Items.FirstOrDefault()?.LeadsWindow == true;

    /// Whether the row holds anything but empty room.
    internal bool HoldsPieces => Items.Any(item => item is not LayoutPiece { Kind.Role.IsEmptyRoom: true });

    internal override IEnumerable<LayoutItem> Descendants() => [this, .. Items.SelectMany(item => item.Descendants())];

    #endregion

    #region Actions - Equality

    public bool Equals(LayoutRow? other) => other is not null && Id == other.Id && Items.SequenceEqual(other.Items);

    public override int GetHashCode() => HashCode.Combine(Id, Items.Count);

    #endregion
}

/// An item a later build added, which this build keeps where it stands
/// without reading it. The device store holds what it is, so a layout this
/// build saves gives it back.
public sealed record LayoutKeptItem(Guid Id) : LayoutItem(Id) {
    #region Actions - Checking

    internal override LayoutProblem? Problem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities) =>
        identities.Add(Id) ? null : LayoutProblem.RepeatedIdentity;

    internal override LayoutItem Pruned() => this;

    internal override LayoutItem Revised(Func<LayoutPiece, LayoutPiece?> revise) => this;

    internal override IEnumerable<LayoutItem> Replaced(Func<LayoutPiece, IEnumerable<LayoutPiece>> make) => [this];

    internal override IEnumerable<LayoutPiece> Pieces() => [];

    internal override LayoutItem Identified(LayoutIdentities identities) => this;

    #endregion
}
