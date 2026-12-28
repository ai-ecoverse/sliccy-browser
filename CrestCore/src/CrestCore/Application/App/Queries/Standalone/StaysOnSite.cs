using CrestCore.Application;

namespace CrestCore.Contracts;

/// Whether a page that moves from one address to the other stays on its site,
/// as `WebAddress.IsSameSite` decides, so what it asked still holds. It reads
/// no state, so a host may ask it without an app.
public sealed record StaysOnSite(string From, string To) : StandaloneQuery<bool> {
    #region Actions - Answering

    internal override bool Answer(StandaloneContext context) => new WebAddress(From).IsSameSite(new WebAddress(To));

    #endregion
}
