using CrestCore.Contracts;

namespace CrestCore.Application;

/// The address field `field`, which holds a button among its own, at its start
/// or its end, whichever half the pointer is over. Near its ends the pointer
/// stays its row's, so a button still lands beside the field.
internal sealed class AddressFieldZone(StandingPiece field) : LayoutZone {
    #region Static Variables

    /// How far in from the field's ends a button still lands beside it.
    private const double EndReach = 14;

    #endregion

    #region Actions - Aiming

    public override LayoutTarget? Target(CarriedPiece carried) {
        return field.Form.IsRail || carried.Layout.Piece(field.Id) is not { } piece
            ? null : Target(piece, field.Frame, field.Buttons, carried.Piece, carried.Pointer);
    }

    /// The place among those the address field `into`, drawn at `frame`, holds
    /// as `buttons` stand that `carried` takes with the pointer at `pointer`,
    /// or null where it goes beside the field or no field holds it.
    public static LayoutFieldTarget? Target(LayoutPiece into, LayoutFrame frame, IEnumerable<StandingButton> buttons, LayoutPiece carried, CarryPoint pointer) {
        var leads = pointer.X < frame.MidX;
        if (carried.Held(leads) is null || !frame.Grown(-EndReach, 0).Contains(pointer.X, pointer.Y)) return null;
        var held = (into.Holds ?? []).Where(button => button.Leads == leads && button.Id != carried.Id).Select(button => button.Id).ToHashSet();
        return new(into.Id, leads, buttons.Count(button => held.Contains(button.CellId) && pointer.X > button.Frame.MidX));
    }

    #endregion
}
