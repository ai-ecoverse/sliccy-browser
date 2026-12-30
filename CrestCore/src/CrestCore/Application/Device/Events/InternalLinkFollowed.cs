using CrestCore.Application;
using CrestCore.Domain;

namespace CrestCore.Contracts;

/// The engine deferred a click that the core decided should open in a routed Space.
public sealed record InternalLinkFollowed(Guid PageId, string Url, bool Foreground, InternalLinkRoute Placement, bool SourceIsCurrent)
    : EngineEvent {
    #region Actions - Routing

    /// Opens only the Space chosen for this click. A changed placement asks the person to retry.
    internal override void Run(CoreTurn turn, Engine engine) {
        var app = turn.App;
        if (engine.Kind != EngineKind.Chromium || app.Pages.Hosted(PageId) is not { } page || !ReferenceEquals(page.Engine, engine)) return;
        if (SourceIsCurrent && page.WindowId == Placement.WindowId && page.SpaceId == Placement.SourceSpaceId
            && app.Device.InternalLinkDestination(page, Url) == Placement.DestinationSpaceId) {
            try {
                Device.OpenRoutedLink(app, turn.Changes, page.WorkspaceId, Placement.WindowId, Placement.DestinationSpaceId,
                    turn.Ids.Next(), Url, Foreground, TabOpening.Link);
                return;
            } catch (Rejected) {
                // The destination may stop accepting tabs before the session can commit.
            }
        }
        if (app.Device.OpenWindow(Placement.WindowId)?.WorkspaceId == page.WorkspaceId)
            turn.Changes.Publish(new PlatformActionRequested(Placement.WindowId, new ShowRejectionNotice(new LinkRouteUnavailable())));
    }

    #endregion
}
