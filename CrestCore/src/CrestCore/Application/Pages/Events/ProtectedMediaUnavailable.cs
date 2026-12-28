using CrestCore.Application;

namespace CrestCore.Contracts;

/// The document asked for an unsupported key system. The page stays where it
/// is: many sites only ask what a browser can play, and a move signs the
/// person out. The core publishes `ProtectedMediaOffered` once for each site
/// the page shows when another engine plays protected media, or
/// `ProtectedMediaUnplayable` once per document when no registered engine on
/// this device can play it.
public sealed record ProtectedMediaUnavailable(Guid PageId, KeySystem KeySystem) : PageEvent(PageId) {
    #region Actions - Pages

    /// An explicit site choice silences both.
    internal override void Apply(Pages pages, Page page, CoreTurn turn) {
        if (page.Phase != PagePhase.Live || pages.Shown(page) is not { } space) return;
        var origin = page.DocumentAddress is { } address ? new WebAddress(address).Origin : null;
        if (origin is not null && pages.Device.ChosenEngine(space.Id, origin) is not null) return;
        if (pages.Engines.PlayingProtectedMedia(page.Engine) is { } player) {
            if (origin is not null && !page.Engine.Supports(EngineCapability.ProtectedMedia) && page.TryProtectedMediaOffer(origin))
                turn.Changes.Publish(new ProtectedMediaOffered(PageId, space.Id, page.WindowId, origin, player.Kind));
            return;
        }
        if (!page.Engine.Supports(EngineCapability.ProtectedMedia) && page.TryProtectedMediaAttempt())
            turn.Changes.Publish(new ProtectedMediaUnplayable(PageId, KeySystem));
    }

    #endregion
}
