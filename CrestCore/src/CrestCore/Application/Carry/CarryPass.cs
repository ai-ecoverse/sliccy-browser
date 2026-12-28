using CrestCore.Contracts;

namespace CrestCore.Application;

/// One step of a carry: the lift begins, or the pointer moves or the content
/// under it scrolls, and the carry aims again, makes room for where it aims,
/// and works out what views show. It changes nothing in the session, so a
/// platform steps it on every move, sending back the state the last step
/// answered.
internal sealed partial class CarryPass {
    #region Static Variables

    /// How far past its sidebar's trailing edge a list still takes a carry
    /// headed out of it.
    private const double ExitBuffer = 24;

    /// How far the pointer must move up or down to set the carry's direction.
    private const double DirectionThreshold = 0.5;

    #endregion

    #region Variables

    private readonly CarryLift lift;
    private readonly CarryScene scene;
    private readonly Func<SidebarLandingPlace, Rejection?> check;
    private readonly bool begins;

    /// The rows the lift shows as, and those it takes out of its lists.
    private readonly IReadOnlySet<CarryRowId> rowIds;
    private readonly IReadOnlySet<CarryRowId> hiddenRowIds;

    private CarryPoint pointer;
    private int direction;
    private LayoutFrame lifted;
    private CarryPoint grab;
    private IReadOnlyList<CarryRow> carried;
    private Guid? aimedSpaceId;
    private CarryTarget? target;
    private CarryTarget? gapTarget;
    private CarryLayout? layout;
    private CarryShape? shape;
    private CarryShape? lastShape;
    private Rejection? refusal;
    private bool enteredPage;

    /// The pointer has held still where it stands for a moment.
    private bool rests;

    private CarryMetrics Metrics => scene.Metrics;

    /// Where the lifted row stood as the layout last measured it.
    private LayoutFrame SourceFrame => layout?.SourceFrame ?? LayoutFrame.Zero;

    #endregion

    #region Constructors

    /// A step of `lift` over `scene` from `previous`, or its first, asking
    /// the session through `check` what refuses a landing.
    internal CarryPass(CarryLift lift, CarryScene scene, CarryState? previous, Func<SidebarLandingPlace, Rejection?> check) {
        this.lift = lift;
        this.scene = scene;
        this.check = check;
        begins = previous is null;
        rowIds = lift.RowIds;
        hiddenRowIds = lift.HiddenRowIds;
        pointer = previous?.Pointer ?? new(0, 0);
        direction = previous?.Direction ?? 0;
        lifted = previous?.Lifted ?? LayoutFrame.Zero;
        grab = previous?.Grab ?? new(0, 0);
        carried = previous?.Carried ?? [];
        aimedSpaceId = previous?.AimedSpaceId;
        target = previous?.Target;
        gapTarget = previous?.GapTarget;
        layout = previous?.Layout;
        shape = previous?.Shape;
        lastShape = previous?.LastShape;
        refusal = previous?.Refusal;
        enteredPage = previous?.EnteredPage ?? false;
    }

    #endregion

    #region Actions - Stepping

    /// The carry once the pointer stands at `at`, after the content under it
    /// scrolled when `contentMoved`, held still there a moment when `rests`.
    internal CarryState Step(CarryPoint at, bool contentMoved, bool rests) {
        this.rests = rests;
        if (begins) {
            Begin(at);
        } else {
            Move(at);
            if (contentMoved) RefreshLayout();
            ResolveTarget();
        }
        return State();
    }

    /// Lifts the row where the pointer grabbed it at `at`: hides what it
    /// carries, and holds it where it stood until the pointer moves. A row
    /// never measured aims at once.
    private void Begin(CarryPoint at) {
        pointer = at;
        var source = scene.Row(lift.Item.Row, lift.SpaceId)?.Frame;
        lifted = source ?? LayoutFrame.Zero;
        grab = source is null ? new(0, 0) : new(at.X - source.X, at.Y - source.Y);
        carried = lift.Picks is null ? Contents(source)
            : [.. scene.Placed(lift.SpaceId).Where(row => rowIds.Contains(row.Key))];
        direction = 0;
        aimedSpaceId = null;
        lastShape = null;
        shape = null;
        refusal = null;
        if (source is not null) {
            IReadOnlyList<CarryRow> removed = lift.Picks is null ? [] : [.. carried.Where(row => row.Arrangement.GivesWay)];
            layout = new CarryLayout(lift.Item.Row, source, lift.Holder, lift.Arrangement,
                [.. carried.Select(row => row.Key).Concat(hiddenRowIds).Distinct()], Gap: null, Grids: [], removed, GapLength: 0, SharesLine());
            var ordered = scene.Run(lift.Section, lift.SpaceId, lift.Holder);
            List<CarryRow> candidates = [.. ordered.Where(row => !layout.Hides(row.Key))];
            int index = ordered.TakeWhile(row => row.Key != lift.Item.Row).Count(row => !layout.Hides(row.Key));
            target = new CarryInsert(lift.Section, index < candidates.Count ? candidates[index].Key : null, index, lift.SpaceId,
                lift.Holder, lift.Arrangement);
            RefreshLayout();
            lastShape = shape = LiftTargetShape();
        } else {
            layout = null;
            target = null;
            ResolveTarget();
        }
        ValidateTarget();
        shape = LiftTargetShape();
    }

    /// Whether the lifted row stands beside another of the split it is in, as
    /// a compact split's tabs do.
    private bool SharesLine() =>
        scene.Row(lift.Item.Row, lift.SpaceId) is { Parent: { } parent } row
        && scene.Rows.Any(other => other.Parent == parent && other.Key != row.Key && other.SpaceId == row.SpaceId && other.Holder == row.Holder
            && row.Arrangement.Axis.Start(other.Frame) < row.Arrangement.Axis.End(row.Frame)
            && row.Arrangement.Axis.End(other.Frame) > row.Arrangement.Axis.Start(row.Frame));

    /// Moves the pointer to `at`, which sets the carry's direction once it
    /// moves far enough up or down.
    private void Move(CarryPoint at) {
        double delta = at.Y - pointer.Y;
        if (Math.Abs(delta) > DirectionThreshold) direction = delta > 0 ? 1 : -1;
        pointer = at;
    }

    /// Aims the carry from where the pointer stands: into the Space whose
    /// column it is over, at the zone and place it reaches, and makes room
    /// there when the aim changed.
    private void ResolveTarget() {
        var previous = target;
        if (scene.ColumnAt(pointer) is { } column && column != (aimedSpaceId ?? lift.SpaceId)) aimedSpaceId = column;
        var spaceId = aimedSpaceId ?? lift.SpaceId;
        var tiles = TilesIn(spaceId);
        var cards = CardsIn(spaceId);
        var zones = VisibleZones(spaceId, tiles, cards);
        if (zones.Count == 0 && previous is not null) {
            target = previous;
        } else {
            target = new CarryAim(lift, scene, spaceId, previous, pointer, rests, InsertionProbe(), grab, layout, tiles, cards, zones)
                .Target(gapTarget);
            if (target?.SplitInsertion is not null) enteredPage = true;
        }
        // The rule that refuses a landing stays the same while the carry aims
        // at it, so the session answers for each landing once.
        if (target is null || target != previous) ValidateTarget();
        if (target != previous) RefreshLayout();
        if (target is not null) lastShape = LiftTargetShape();
        shape = LiftTargetShape();
    }

    /// Lets go of a landing the lift's drop targets do not offer, and finds
    /// the rule that refuses the one they do.
    private void ValidateTarget() {
        if (target is null) {
            refusal = null;
            return;
        }
        if (lift.Targets.Refusal is null && !target.IsOffered(lift)) {
            target = null;
            refusal = null;
            return;
        }
        refusal = lift.Targets.Refusal ?? target.Refusal(lift, check);
    }

    /// Where a carry passes rows from: the pointer, or a tall block's moving
    /// edge while it heads up or down a column of its own Space. A tab carried
    /// alone and anything lifted off a card pass rows as one row does, however
    /// tall they were drawn.
    private CarryPoint InsertionProbe() {
        if (layout is null || (lift.Picks is null && lift.Item.PassesByPointer) || lift.Arrangement.PassesByPointer
            || lift.Arrangement.Axis != CarryAxis.Down || lifted.Height <= Metrics.RowHeight * CarryAim.TallRows
            || direction == 0
            || (aimedSpaceId is not null && aimedSpaceId != lift.SpaceId))
            return pointer;
        double top = pointer.Y - grab.Y;
        return pointer with { Y = direction > 0 ? top + lifted.Height : top };
    }

    /// The shape the carried row takes: its own where a rule refuses the
    /// landing, none for a row that never changes shape, and otherwise the
    /// landing's, or the shape it rests in, a tile staying a tile.
    private CarryShape? LiftTargetShape() {
        if (refusal is not null) return lift.Arrangement.RestingShape;
        if (!lift.Item.MorphsIntoTarget) return null;
        var resting = lastShape == CarryShape.Tile ? CarryShape.Tile : lift.Section.RestingShape(lift.Arrangement);
        return target is null ? resting : target.Shape(resting);
    }

    /// The rows inside a lifted folder at `source`, which ride along with it,
    /// after its own heading along its line, placed from its own corner.
    private IReadOnlyList<CarryRow> Contents(LayoutFrame? source) {
        if (!lift.Item.CarriesContents || source is null) return [];
        var axis = lift.Arrangement.Axis;
        return [.. scene.Placed(lift.SpaceId)
            .Where(row => row.Shown && row.Key != lift.Item.Row && row.Holder == lift.Holder && source.Contains(row.Frame)
                && axis.Start(row.Frame) > axis.Start(source))
            .OrderBy(row => axis.Start(row.Frame)).Select(row => row with { Frame = row.Frame.Offset(-source.X, -source.Y) })];
    }

    #endregion
}
