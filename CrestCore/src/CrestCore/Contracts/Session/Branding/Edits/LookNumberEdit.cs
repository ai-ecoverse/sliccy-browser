namespace CrestCore.Contracts;

/// Moves one of the look's numbers, `Number`, to `Value`, held between 0 and 1.
public sealed record LookNumberEdit(LookNumber Number, double Value) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) => Number.Setting(look, Value) with { HasCustomAppearance = true };

    #endregion
}
