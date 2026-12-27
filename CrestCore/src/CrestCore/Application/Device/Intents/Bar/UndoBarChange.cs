using CrestCore.Application;

namespace CrestCore.Contracts;

/// Takes back the last change to this device's bar made while the app runs,
/// when the device still holds `ExpectedRevision`; nothing happens where
/// there is none. Refused as `ApplyBarPreset` is.
public sealed record UndoBarChange(long ExpectedRevision) : BarLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.UndoBar(turn.Changes, ExpectedRevision);

    #endregion
}
