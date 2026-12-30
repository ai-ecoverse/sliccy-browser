using CrestCore.Application;

namespace CrestCore.Contracts;

/// What a page's engine is told to enforce for a site: the answer for every
/// capability an engine enforces itself, each as a request for it would be
/// answered now. The platform hands each one to the page's engine with
/// `SetSitePermission` when the page shows a new document and when the
/// Space's choices change, so a choice made in Site Controls or Settings
/// reaches a page that is already open.
public sealed record EnforcedSitePermissions(Guid SpaceId, SiteOrigin Origin) : Query<IReadOnlyList<EnforcedSitePermission>> {
    #region Actions - Answering

    internal override IReadOnlyList<EnforcedSitePermission> Answer(CrestApp app) =>
        [.. SitePermission.All.Where(permission => permission.IsEngineEnforced)
            .Select(permission => EnforcedSitePermission.Of(permission, app.Device.Decision(SpaceId, Origin, permission)))];

    #endregion
}
