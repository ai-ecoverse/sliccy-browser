namespace CrestCore.Contracts;

/// Gives the Space's crest the part `Option` names: a shape, field, band, border or arrangement.
public sealed record CrestPartEdit(CrestPartOption Option) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) =>
        look with { Crest = Option.Dressing(look.Crest), HasCustomAppearance = true };

    #endregion
}
