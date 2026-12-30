using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses the material the sidebar's layers are drawn with.
public sealed record ChooseSurfaceMaterial(SurfaceMaterial Material) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { SurfaceMaterial = Material });

    #endregion
}
