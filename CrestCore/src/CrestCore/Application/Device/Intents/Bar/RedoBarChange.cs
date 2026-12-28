using CrestCore.Application;

namespace CrestCore.Contracts;

/// Makes the last change to the bar Undo took back again, when the device
/// still holds `ExpectedRevision`; nothing happens where there is none.
/// Refused as `ApplyBarPreset` is.
public sealed record RedoBarChange(long ExpectedRevision) : BarLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.RedoBar(turn.Changes, ExpectedRevision);

    #endregion
}
