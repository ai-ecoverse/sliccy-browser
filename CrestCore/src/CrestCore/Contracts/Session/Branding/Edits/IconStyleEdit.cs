namespace CrestCore.Contracts;

/// Draws the Space's icon as `Style`: its crest, or its plain symbol or emoji.
public sealed record IconStyleEdit(SpaceIconStyle Style) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) => look with { IconStyle = Style, HasCustomAppearance = true };

    #endregion
}
