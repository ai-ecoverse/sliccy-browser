namespace CrestCore.Contracts;

/// What a card can offer, with the words and symbol it shows. An action of the
/// software update knows from the updater's facts whether it can run now.
/// An action travels as its index in `All`, so `All` is append-only.
[HasVisitor]
public sealed class SidebarWidgetAction {
    #region Static Variables

    public static readonly SidebarWidgetAction ShowTab = new("showTab", "Show Tab", "globe");
    public static readonly SidebarWidgetAction HideNowPlaying = new("hideNowPlaying", "Hide Now Playing", "xmark",
        help: "Hide until this tab plays again");
    public static readonly SidebarWidgetAction Mute = new("mute", "Mute", "speaker.wave.2.fill");
    public static readonly SidebarWidgetAction Unmute = new("unmute", "Unmute", "speaker.slash.fill");
    public static readonly SidebarWidgetAction Play = new("play", "Play", "play.fill", isProminent: true);
    public static readonly SidebarWidgetAction Pause = new("pause", "Pause", "pause.fill", isProminent: true);
    public static readonly SidebarWidgetAction PreviousTrack = new("previousTrack", "Previous Track", "backward.fill");
    public static readonly SidebarWidgetAction NextTrack = new("nextTrack", "Next Track", "forward.fill");
    public static readonly SidebarWidgetAction HideUpdate = new("hideUpdate", "Hide Update", "xmark",
        help: "Hide until you check for updates");
    public static readonly SidebarWidgetAction OpenReleaseNotes = new("openReleaseNotes", "What's New", "",
        "Open the update's release notes");
    public static readonly SidebarWidgetAction SkipUpdate = new("skipUpdate", "Skip", "forward.end", "Skip This Version",
        offers: update => update.CanSkip);
    public static readonly SidebarWidgetAction DownloadUpdate = new("downloadUpdate", "Download", "arrow.down.circle",
        "Download Update", isProminent: true, offers: update => update.CanDownload && !update.IsInformationOnly);
    public static readonly SidebarWidgetAction DismissUpdate = new("dismissUpdate", "Dismiss", "xmark",
        offers: _ => true);
    public static readonly SidebarWidgetAction DeclineAutomaticChecks = new("declineAutomaticChecks", "Not Now", "clock",
        offers: _ => true);
    public static readonly SidebarWidgetAction CheckAutomatically = new("checkAutomatically", "Check Automatically",
        "arrow.trianglehead.2.clockwise.rotate.90", isProminent: true, offers: _ => true);

    /// Opens the page of a release that is only on the website.
    public static readonly SidebarWidgetAction ViewRelease = new("viewRelease", "View Release", "arrow.up.right",
        isProminent: true, offers: update => update is { IsInformationOnly: true, InformationUrl: not null });
    public static readonly SidebarWidgetAction CancelUpdate = new("cancelUpdate", "Cancel", "xmark",
        offers: update => update.CanCancel);
    public static readonly SidebarWidgetAction RestartToUpdate = new("restartToUpdate", "Restart", "arrow.down.to.line",
        "Restart and Update", isProminent: true, offers: update => update.CanRestart);
    public static readonly SidebarWidgetAction RetryInstallation = new("retryInstallation", "Retry", "arrow.clockwise",
        "Try Quitting Again", isProminent: true, offers: update => update.CanRetry);

    public static IReadOnlyList<SidebarWidgetAction> All { get; } = [
        ShowTab, HideNowPlaying, Mute, Unmute, Play, Pause, PreviousTrack, NextTrack, HideUpdate, OpenReleaseNotes,
        SkipUpdate, DownloadUpdate, DismissUpdate, DeclineAutomaticChecks, CheckAutomatically, ViewRelease, CancelUpdate,
        RestartToUpdate, RetryInstallation
    ];

    #endregion

    #region Variables

    public string Name { get; }
    [Localized]
    public string Title { get; }
    public string Symbol { get; }
    [Localized]
    public string AccessibilityLabel { get; }
    [Localized]
    public string Help { get; }
    public bool IsProminent { get; }

    /// Whether the updater can do it now.
    private readonly Func<SidebarWidgetUpdate, bool>? offers;

    #endregion

    #region Constructors

    private SidebarWidgetAction(string name, string title, string symbol, string? accessibilityLabel = null,
        string? help = null, bool isProminent = false, Func<SidebarWidgetUpdate, bool>? offers = null) {
        Name = name;
        Title = title;
        Symbol = symbol;
        AccessibilityLabel = accessibilityLabel ?? title;
        Help = help ?? AccessibilityLabel;
        IsProminent = isProminent;
        this.offers = offers;
    }

    #endregion

    #region Actions - Offers

    internal bool IsOffered(SidebarWidgetUpdate update) => offers?.Invoke(update) ?? false;

    #endregion

    #region Actions - Lookup

    public static SidebarWidgetAction? Named(string? name) => All.FirstOrDefault(action => action.Name == name);

    #endregion
}
