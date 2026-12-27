using CrestCore.Contracts;

namespace CrestCore.Application;

/// The media sessions the pages' documents hold, and which one owns the
/// system's Now Playing. Each page holds its own document's session, so one
/// goes with its page. What is published names only sessions a person may see
/// now: a tab's, in a Space this process may show, never one of a private
/// window or of a page no tab owns.
internal sealed class MediaSessions(Device device, Pages pages) {
    #region Variables

    /// How many sessions were ever shown, which orders them.
    private ulong ordinals;

    /// The sessions as the core last published them.
    private MediaSessionsChanged published = new([], NowPlayingPageId: null);

    #endregion

    #region Actions - Reports

    /// Takes what the document of `page` reports, unless the report is stale
    /// or names another document or address than the page shows. Two pages may
    /// show one tab, each in a window of its own; the one that reports last
    /// holds the tab's session.
    internal void Take(Page page, ReportMediaSession report) {
        if (page.Media is not { } session || page.Live.Url != report.Location || !session.Accepts(report)) return;
        session.Take(report, () => ++ordinals);
        if (!session.IsShown || page.TabId is not { } tabId) return;
        foreach (var other in pages.All)
            if (other != page && other.WorkspaceId == page.WorkspaceId && other.TabId == tabId) other.Media?.End();
    }

    #endregion

    #region Actions - Publishing

    /// Hands `publish` the sessions when they changed since the core last
    /// published them, whether a page reported, a Space locked or a tab went.
    /// The caller holds the lock.
    internal void Publish(Action<Change> publish) {
        var current = Current();
        if (current.Equals(published)) return;
        published = current;
        publish(current);
    }

    /// The sessions a person may see now, which may be fewer than the core last
    /// published while a cloud merge that locked a Space still saves. The
    /// caller holds the lock.
    internal MediaSessionsChanged Current() {
        Page[] shown = [.. pages.All.Where(IsVisible).OrderBy(page => page.Media!.Ordinal).TakeLast(MediaSessionOrder.MaximumSessions)];
        Page? owner = null;
        foreach (var page in shown)
            if (page.Media!.CanOwnNowPlaying && (owner is null || page.Media.OwnsBefore(owner.Media!))) owner = page;
        return new([.. shown.Select(page => page.Media!.State(page.Id)!)], owner?.Id);
    }

    private bool IsVisible(Page page) => page.Media is { IsShown: true } && page.TabId is not null
        && device.Attached(page.WorkspaceId) is { IsPrivateBrowsing: false } && pages.Shown(page) is not null;

    #endregion
}
