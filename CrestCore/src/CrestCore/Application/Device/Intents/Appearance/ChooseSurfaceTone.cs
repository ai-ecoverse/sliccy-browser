using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses whether that material, and the text on it, reads light or dark.
public sealed record ChooseSurfaceTone(SurfaceTone Tone) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { SurfaceTone = Tone });

    #endregion
}
