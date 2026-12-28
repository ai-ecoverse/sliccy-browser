using CrestCore.Application;

namespace CrestCore.Contracts;

/// Sets what a Settings slider sets, `Target` as its row named it, to the
/// number `Value` the person picked; the target holds it to its range and
/// step.
public sealed record SetSettingsNumber(SettingsNumberTarget Target, double Value) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) {
        ArgumentNullException.ThrowIfNull(Target);
        turn.Commit(Target.Setting(Value));
    }

    #endregion
}
