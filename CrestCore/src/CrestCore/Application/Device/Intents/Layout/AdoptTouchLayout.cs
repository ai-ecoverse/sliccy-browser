using CrestCore.Application;

namespace CrestCore.Contracts;

/// Publishes this device's wide layout, as a touch platform starting asks, and
/// again once it learns whether the system draws its own column of buttons
/// beside the window. A layout the person never changed is then the one that
/// goes with that column. Nothing happens where people don't arrange by touch.
public sealed record AdoptTouchLayout(bool HasSystemColumn) : DeviceLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.AdoptTouchLayout(turn.Changes, HasSystemColumn);

    #endregion
}
