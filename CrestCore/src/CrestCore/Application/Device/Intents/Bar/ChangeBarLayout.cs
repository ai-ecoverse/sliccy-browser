using CrestCore.Application;

namespace CrestCore.Contracts;

/// Makes `Edit` to this device's bar and keeps the result as the person's,
/// as a change Undo takes back, when the device still holds
/// `ExpectedRevision`. `Facts` say what the screen has room for, or are null
/// where the change is made without the bar in sight, as Settings moves it;
/// then nothing is asked to fit. Refused with `BarIsFull` where there is no
/// room, `LayoutOutdated` when the bar changed since the editor read it, and
/// `LayoutReadOnly` when a later build wrote it.
public sealed record ChangeBarLayout(BarEdit Edit, BarFacts? Facts, long ExpectedRevision) : BarLayoutIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) => device.ChangeBar(turn.Changes, Edit, Facts, ExpectedRevision);

    #endregion
}
