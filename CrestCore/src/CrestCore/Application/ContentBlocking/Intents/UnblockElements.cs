using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows again what the person blocked on the site `PageUrl` shows: the core
/// removes the rules of their own filters that hide elements on its host.
/// `ElementsUnblocked` names `RequestId` once a page of `Engine` that reloads
/// shows them.
public sealed record UnblockElements(Guid RequestId, string PageUrl, EngineKind Engine) : FilterSubscriptionIntent {
    #region Actions - Content blocking

    internal override IReadOnlyList<Change> Route(CrestApp app) {
        var changes = base.Route(app);
        app.Filters.AnnounceOnceUpdated(new ElementsUnblocked(RequestId), Engine);
        return changes;
    }

    internal override bool Apply(Device device) =>
        ElementRule.HostOf(PageUrl) is { } host && device.RemoveCustomFilters(line => ElementRule.Hides(line, host));

    #endregion
}
