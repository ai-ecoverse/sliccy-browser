using CrestCore.Application;

namespace CrestCore.Contracts;

/// Publishes this device's bar, as a platform starting asks: the one the
/// person arranged, or Crest's own, with what its history holds.
public sealed record AdoptBarLayout : BarLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => turn.Changes.Publish(device.BarChanged);

    #endregion
}
