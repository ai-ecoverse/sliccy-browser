using CrestCore.Application;

namespace CrestCore.Contracts;

/// A short row of items a person reorders by dragging one along it: how it
/// arranges them, what becomes of one carried away from it, the fewest it
/// keeps and the most it takes, and which place an item carried over it aims
/// at. A platform measures the places, recognizes the gesture and draws;
/// `AimStrip` answers with the rest.
///
/// A kind travels as its index in `All`, so `All` is append-only.
public sealed class StripKind {
    #region Static Variables

    /// A Space's pinned extensions, in one line or a layout piece's cells. A
    /// tile takes the place it stands nearest.
    public static readonly StripKind PinnedExtensions = new(name: "pinnedExtensions", CarryArrangement.Grid, StripExit.HoldsLast,
        aims: pass => pass.NearestPlace());

    /// The extensions Site Controls lists for a page, line under line. A tile
    /// takes the cell its middle is in.
    public static readonly StripKind SiteExtensions = new(name: "siteExtensions", CarryArrangement.Grid, StripExit.HoldsLast,
        aims: pass => pass.CellUnderItem());

    /// The actions on top of Site Controls, which share their row's width. An
    /// action takes the share of the row its middle is in, and one carried
    /// off the row leaves it unless it is the last.
    public static readonly StripKind SiteActions = new(name: "siteActions", CarryArrangement.StripAcross, StripExit.TakesOut,
        aims: pass => pass.ShareUnderItem(), fewest: SiteControlTopActions.MinimumCount, most: SiteControlTopActions.MaximumCount,
        held: app => app.Device.SiteControlTopActions.Actions.Count);

    /// The cards of a split, side by side. A card takes the place after every
    /// other the pointer has passed the middle of.
    public static readonly StripKind SplitCards = new(name: "splitCards", CarryArrangement.ChipsAcross, StripExit.HoldsLast,
        aims: pass => pass.PlaceAfterPassed());

    public static IReadOnlyList<StripKind> All { get; } = [PinnedExtensions, SiteExtensions, SiteActions, SplitCards];

    #endregion

    #region Variables

    public string Name { get; }

    /// How the strip lays its items out, which decides when one is passed and
    /// whether the rest close up along the line or move from place to place.
    public CarryArrangement Arrangement { get; }

    /// What becomes of an item carried away from the strip.
    public StripExit Exit { get; }

    /// The fewest items the strip keeps, below which none leaves it.
    internal int Fewest { get; }

    /// The most items the strip takes, or null for any number.
    internal int? Most { get; }

    private readonly Func<StripPass, int?> aims;
    private readonly Func<CrestApp, int>? held;

    #endregion

    #region Constructors

    private StripKind(string name, CarryArrangement arrangement, StripExit exit, Func<StripPass, int?> aims, int fewest = 0, int? most = null,
        Func<CrestApp, int>? held = null) {
        Name = name;
        Arrangement = arrangement;
        Exit = exit;
        Fewest = fewest;
        Most = most;
        this.aims = aims;
        this.held = held;
    }

    #endregion

    #region Actions - Aiming

    /// How many of the places `scene` measures hold an item: all of them,
    /// unless the strip shows places it has yet to fill, whose items `app`
    /// counts.
    internal int Held(StripScene scene, CrestApp app) => Math.Min(held?.Invoke(app) ?? scene.Slots.Count, scene.Slots.Count);

    /// The place the item `pass` carries aims at, or null where it is over
    /// none.
    internal int? Aim(StripPass pass) => aims(pass);

    #endregion
}
