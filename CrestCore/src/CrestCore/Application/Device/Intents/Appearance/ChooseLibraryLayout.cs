using CrestCore.Application;

namespace CrestCore.Contracts;

/// Chooses how the Library lays out what it lists, on every Space and window.
public sealed record ChooseLibraryLayout(LibraryLayout Layout) : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseAppearance(turn.Changes, appearance => appearance with { LibraryLayout = Layout });

    #endregion
}
