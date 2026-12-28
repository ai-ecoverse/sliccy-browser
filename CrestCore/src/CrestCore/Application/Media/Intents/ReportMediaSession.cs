using CrestCore.Application;

namespace CrestCore.Contracts;

/// What the document `Document`, at `Location` in the page `PageId` names,
/// plays now, as its engine saw it: everything a session says but its
/// artwork, which stays with the platform. `Document` is the identity
/// `PageState.MediaDocument` gave the platform, and `Sequence` grows with each
/// report of it. A report that is stale, or names a page, a document or an
/// address the core no longer shows, changes nothing.
public sealed record ReportMediaSession(Guid PageId, string Document, long Sequence, string Location, bool Active, string? Title,
    string? Artist, string? Album, MediaPlaybackState Playback, bool Audible, bool Muted, IReadOnlyList<MediaSessionAction> Actions)
    : PageIntent {
    #region Actions - Pages

    internal override void Apply(Pages pages, CoreTurn turn) {
        if (pages.Hosted(PageId) is { } page) turn.App.MediaSessions.Take(page, this);
    }

    #endregion
}
