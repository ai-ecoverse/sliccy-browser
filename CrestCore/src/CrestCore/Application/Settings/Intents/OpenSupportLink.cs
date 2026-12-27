using CrestCore.Application;

namespace CrestCore.Contracts;

/// Opens the community or support page `Link` names in a tab, as About's
/// Community and support rows do. The window in use performs it, through
/// `OpenWebLink`.
public sealed record OpenSupportLink(SupportLink Link) : TurnIntent {
    #region Actions - Routing

    internal override void Run(CoreTurn turn) {
        ArgumentNullException.ThrowIfNull(Link);
        turn.Changes.Publish(new PlatformActionRequested(WindowId: null, new OpenWebLink(Link.Url)));
    }

    #endregion
}
