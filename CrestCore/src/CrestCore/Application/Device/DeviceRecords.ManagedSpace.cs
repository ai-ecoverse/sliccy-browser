namespace CrestCore.Application;

/// What of the device store tells where the managed Space's pages have been,
/// which that Space's own store keeps instead. The windows, tabs and link
/// rules that name the Space do so by its identities, or are the person's own,
/// and stay.
internal sealed partial record DeviceRecords {
    #region Actions - Managed Space

    /// What these records hold of the Space `spaceId`, whose profile is `profileId`.
    public DeviceRecords Of(Guid spaceId, Guid profileId) => Splitting(id => id == spaceId, id => id == profileId, Empty);

    /// These records without what `Of` answers.
    public DeviceRecords Without(Guid spaceId, Guid profileId) => Splitting(id => id != spaceId, id => id != profileId, this);

    /// `records` holding, of each kind that belongs to one Space or profile,
    /// what these records hold for the ones `space` and `profile` say.
    private DeviceRecords Splitting(Func<Guid, bool> space, Func<Guid, bool> profile, DeviceRecords records) => records with {
        SitePermissions = [.. SitePermissions.Where(record => space(record.Space))],
        TabGroups = [.. TabGroups.Where(group => space(group.SpaceId))],
        PaletteMemories = PaletteMemories.Where(memory => space(memory.Key)).ToDictionary(),
        BlockingSites = [.. BlockingSites.Where(site => space(site.SpaceId))],
        Downloads = [.. Downloads.Where(preferences => space(preferences.SpaceId))],
        SiteZoom = [.. SiteZoom.Where(choice => profile(choice.ProfileId))]
    };

    #endregion
}
