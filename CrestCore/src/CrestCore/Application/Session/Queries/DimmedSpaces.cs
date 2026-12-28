using CrestCore.Application;

namespace CrestCore.Contracts;

/// Each of the workspace's Spaces, in order, as a dark window draws it with
/// its colors dimmed as far as this device asks. It changes with the
/// device's dimming, a Space's look, and the Spaces the workspace holds.
[RefreshedBy(
    typeof(DeviceAppearanceChanged),
    typeof(SpaceSettingsChanged),
    typeof(SpacesChanged),
    typeof(WorkspaceClosed),
    typeof(WorkspaceOpened))]
public sealed record DimmedSpaces(Guid WorkspaceId) : Query<DimmedSpacesAnswer> {
    #region Actions - Answering

    internal override DimmedSpacesAnswer Answer(CrestApp app) {
        double dimming = app.Device.Appearance.DarkSpaceDimming;
        return new([.. app.Device.Workspace(WorkspaceId).Current.Spaces
            .Select(space => (space.Id, space.Settings.Look))
            .Select(space => new DimmedSpace(space.Id, space.Look.Appearing(dimming).Painted(icon: space.Look.AccentFill)))]);
    }

    #endregion
}
