using CrestCore.Contracts;

namespace CrestCore.Application;

/// What this device keeps of the managed account's Space, which comes and goes
/// with the Space's own store; see `ManagedSpaceStore`.
internal sealed partial class Device {
    #region Actions - Managed Space

    /// Whether `spaceId` is the persistent session's managed Space. Called
    /// without the device lock, since it reads the session.
    internal bool IsManaged(Guid spaceId) => Persistent() is (_, var authority) && authority.Current.Space(spaceId) is { IsManaged: true };

    /// The managed Space `spaceId` came back with `records`, which its store
    /// kept of it. Called without the device lock, since it reads the sessions.
    internal void Rejoin(Guid spaceId, DeviceRecords records, ChangeFeed changes) {
        var groups = PermissionGroups();
        lock (gate) {
            keptPermissions.Restore([.. keptPermissions.PersistentRecords, .. records.SitePermissions]);
            keptSiteZoom.Restore([.. keptSiteZoom.Choices, .. records.SiteZoom]);
            paletteMemories = paletteMemories.SetItems(records.PaletteMemories);
            downloads.RemoveAll(kept => kept.SpaceId == spaceId);
            downloads.AddRange(records.Downloads);
            foreach (var site in records.BlockingSites) contentBlocking.SetBlocking(site.SpaceId, site.Origin, blocks: false, keeps: true);
            if (records.SitePermissions.Count > 0) changes.Publish(new SitePermissionsChanged(spaceId, PermissionRecords(spaceId, groups), []));
            if (records.BlockingSites.Count > 0) changes.Publish(new SiteContentBlockingChanged(contentBlocking.BlockingSites));
            if (records.Downloads.Count > 0) changes.Publish(new DownloadPreferencesChanged([.. downloads]));
        }
    }

    #endregion
}
