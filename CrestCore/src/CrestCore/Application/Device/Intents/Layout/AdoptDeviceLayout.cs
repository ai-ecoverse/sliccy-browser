using CrestCore.Application;

namespace CrestCore.Contracts;

/// Publishes this device's layout, as a platform starting asks: the one the
/// person customized, or the one today's settings describe, with what its
/// history holds.
public sealed record AdoptDeviceLayout : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => turn.Changes.Publish(device.LayoutChanged);

    #endregion
}
