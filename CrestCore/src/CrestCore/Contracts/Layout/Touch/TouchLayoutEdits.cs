using CrestCore.Application;

namespace CrestCore.Contracts;

/// The side along `Edge` as wide as it settles for touch: closed, a rail, or a
/// wide side from the narrowest its rows of buttons fit in. A closed side
/// opens, and one that holds pieces goes no further than a rail.
public sealed record SetTouchSideWidth(LayoutEdge Edge, double Extent) : LayoutEdit {
    internal override DeviceLayout Applied(DeviceLayout layout, LayoutEditRoom room, Func<DeviceLayout, LayoutProblem?> check) {
        if (!Edge.IsSide || !double.IsFinite(Extent)) return layout;
        var side = new TouchSide(layout.Region(Edge));
        var width = side.Settled(Extent);
        return side.Region.IsOpen ? layout.SettingWidth(Edge, width, room) : layout.Opening(Edge, width);
    }
}

/// The piece `Id` as one of `Kind` in the same place, with the same identity,
/// as the Spaces turn from every Space to one button and back.
public sealed record ReplaceLayoutPiece(Guid Id, LayoutPieceKind Kind) : LayoutEdit {
    internal override DeviceLayout Applied(DeviceLayout layout, LayoutEditRoom room, Func<DeviceLayout, LayoutProblem?> check) =>
        layout.Replacing(Id, Kind, room);
}
