using CrestCore.Contracts;

namespace CrestCore.Application;

/// How a component gives way where its row runs out of room: empty room
/// goes first, then pieces fold into the row's More menu in their kind's
/// order. Each member says what it does, so the pass never asks which one it
/// has.
internal sealed class LayoutSqueeze {
    #region Static Variables

    /// Stays in view whatever room is left, however narrow it draws.
    public static readonly LayoutSqueeze Keeps = new(vanishesFirst: false, offersMenuRow: false);

    /// Stays in view at its own width, as what the system draws does.
    public static readonly LayoutSqueeze Stands = new(vanishesFirst: false, offersMenuRow: false, keepsWidth: true);

    /// Empty room, which a row gives up before anything else.
    public static readonly LayoutSqueeze Vanishes = new(vanishesFirst: true, offersMenuRow: false);

    /// Folds into the row's More menu, where it is offered as a row.
    public static readonly LayoutSqueeze FoldsIntoMore = new(vanishesFirst: false, offersMenuRow: true);

    /// Leaves the row with nothing in its place, as a piece with no menu row
    /// does.
    public static readonly LayoutSqueeze Drops = new(vanishesFirst: false, offersMenuRow: false);

    #endregion

    #region Variables

    /// Whether the row gives it up before anything else.
    public bool VanishesFirst { get; }

    /// Whether, folded, it stands in the row's More menu.
    public bool OffersMenuRow { get; }

    /// Whether it keeps its width where the layout editor narrows even the
    /// buttons of a row that holds more than fits.
    public bool KeepsWidth { get; }

    #endregion

    #region Constructors

    private LayoutSqueeze(bool vanishesFirst, bool offersMenuRow, bool keepsWidth = false) {
        VanishesFirst = vanishesFirst;
        OffersMenuRow = offersMenuRow;
        KeepsWidth = keepsWidth;
    }

    #endregion
}
