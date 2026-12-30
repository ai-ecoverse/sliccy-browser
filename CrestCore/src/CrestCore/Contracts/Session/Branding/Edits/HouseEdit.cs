namespace CrestCore.Contracts;

/// Starts the look over from `House`, a full set of colors, texture, sidebar and crest.
public sealed record HouseEdit(SpaceHouse House) : SpaceLookEdit {
    #region Actions - Applying

    internal override SpaceBranding Edited(SpaceBranding look) => House.Applying(look);

    #endregion
}
