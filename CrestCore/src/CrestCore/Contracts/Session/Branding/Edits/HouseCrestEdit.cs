namespace CrestCore.Contracts;

/// Wears the crest of `House` as the Space's icon, in the Space's own colors, and nothing else of the house.
public sealed record HouseCrestEdit(SpaceHouse House) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) => House.WearingCrest(look);

    #endregion
}
