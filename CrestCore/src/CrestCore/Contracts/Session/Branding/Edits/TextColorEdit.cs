namespace CrestCore.Contracts;

/// Colors the sidebar's text as `Mode` does.
public sealed record TextColorEdit(SpaceTextColorMode Mode) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) => look with { TextColorMode = Mode, HasCustomAppearance = true };

    #endregion
}
