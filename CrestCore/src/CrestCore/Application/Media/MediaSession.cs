using CrestCore.Contracts;

namespace CrestCore.Application;

/// What one document of a page plays, as its reports tell it. The core issues
/// the document's identity when it commits, and every report names it, so
/// nothing an earlier document says late reaches the one that took its place.
/// Only media a person can control is shown: a session that offers play or
/// pause, the transport a player has. A notification chime or another short
/// sound a script plays offers neither. A muted session already shown stays,
/// since an engine may withdraw a muted page's controls and its card is where
/// it is unmuted.
internal sealed class MediaSession(string document) {
    #region Static Variables

    /// The longest title, artist or album shown; a longer one is left out.
    private const int MaximumTextLength = 512;

    #endregion

    #region Variables

    /// The identity the core issued for the document.
    internal string Document => document;

    /// The document is gone, or another page took its tab's session, so it says nothing more.
    private bool hasEnded;

    private long lastSequence;

    /// Where the session stands among every session, from when it was first shown.
    private ulong? ordinal;

    /// The person hid the session's card, which stays hidden until playback starts afresh.
    private bool isHidden;

    /// What the document last reported, while its session is shown.
    private ReportMediaSession? shown;

    internal bool IsShown => shown is not null;
    internal ulong Ordinal => ordinal ?? 0;

    /// Whether the session can own the system's Now Playing.
    internal bool CanOwnNowPlaying => shown is { Playback: not MediaPlaybackState.None };

    /// What the page's tab says about its sound, or null while it plays none.
    /// An engine may still call muted playback audible, so muting decides
    /// before audibility does.
    internal TabStatusKind? Status => shown switch {
        { Muted: true } report => report.Audible || report.Playback == MediaPlaybackState.Playing ? TabStatusKind.Muted : null,
        { Audible: true } => TabStatusKind.Playing,
        _ => null
    };

    #endregion

    #region Actions - Reports

    /// Whether `report` is news of this document: it names the document while
    /// it is the page's own, and is newer than the last one taken.
    internal bool Accepts(ReportMediaSession report) =>
        !hasEnded && report.Document == document && report.Sequence > lastSequence;

    /// Takes an accepted report, which shows the session or withdraws it.
    /// `next` gives its place among the sessions the first time it is shown.
    internal void Take(ReportMediaSession report, Func<ulong> next) {
        lastSequence = report.Sequence;
        if (!report.Active || !IsControllable(report)) {
            shown = null;
            return;
        }
        if (report.Playback == MediaPlaybackState.Playing && shown?.Playback != MediaPlaybackState.Playing) isHidden = false;
        ordinal ??= next();
        shown = report;
    }

    /// The person hid the session's card. The session goes on, and so does its tab's mark.
    internal void Hide() => isHidden = true;

    /// The page's renderer stopped, an error page took the document's place, or
    /// another page took its tab's session.
    internal void End() {
        hasEnded = true;
        shown = null;
    }

    private bool IsControllable(ReportMediaSession report) =>
        report.Actions.Contains(MediaSessionAction.Play) || report.Actions.Contains(MediaSessionAction.Pause)
        || report.Muted && IsShown;

    #endregion

    #region Actions - Reading

    /// Whether the session owns the system's Now Playing before `other`:
    /// playing before paused, audible before silent, then the later one.
    internal bool OwnsBefore(MediaSession other) =>
        (shown?.Playback, shown?.Audible, Ordinal).CompareTo((other.shown?.Playback, other.shown?.Audible, other.Ordinal)) > 0;

    /// The session as the page `pageId` names shows it, or null while it is not shown.
    internal MediaSessionState? State(Guid pageId) => shown is { } report
        ? new(pageId, document, Text(report.Title), Text(report.Artist), Text(report.Album), report.Playback, report.Audible,
            report.Muted, [.. report.Actions.Distinct().Order()], isHidden, Status)
        : null;

    private static string? Text(string? text) => text?.Trim() is { Length: > 0 and <= MaximumTextLength } trimmed ? trimmed : null;

    #endregion
}
