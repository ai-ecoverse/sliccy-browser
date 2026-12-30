namespace CrestCore.Contracts;

/// Draws `Charge` on the Space's crest, or the crest's own heraldic figure where it is null. `Symbol`
/// becomes that own figure; where it is null the crest keeps the one it has, so leaving a letter or an emoji
/// for heraldry brings it back.
public sealed record CrestChargeEdit(CrestCharge? Charge, CrestSymbol? Symbol = null) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) =>
        look with { Crest = look.Crest with { Charge = Charge, Symbol = Symbol ?? look.Crest.Symbol }, HasCustomAppearance = true };

    #endregion
}
