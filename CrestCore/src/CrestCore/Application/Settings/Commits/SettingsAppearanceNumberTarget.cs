using CrestCore.Application;

namespace CrestCore.Contracts;

/// A number of this device's appearance, such as Peek's size.
public sealed record SettingsAppearanceNumberTarget(AppearanceNumber Number) : SettingsNumberTarget {
    #region Actions - Setting

    internal override TurnIntent Setting(double value) => new SetAppearanceNumber(Number, value);

    #endregion
}
