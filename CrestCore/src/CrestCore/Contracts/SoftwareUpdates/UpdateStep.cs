namespace CrestCore.Contracts;

/// Where an installed Crest's update stands, from nothing under way through
/// the installed build, with what the software update settings and the
/// sidebar's card show for it and what each offers. A platform's updater
/// reports the step it is in, and both draw it from these members alone. A
/// step travels as its index in `All`, so `All` is append-only.
public sealed class UpdateStep {
    #region Static Variables

    /// Nothing is under way, so the settings show no step, only their own Check for Updates….
    public static readonly UpdateStep Idle = new(name: "idle", title: "Software Update", showsStatus: false,
        isWorking: false, isTransferring: false, offers: []);

    /// The updater asks whether to check by itself.
    public static readonly UpdateStep Permission = new(name: "permission", title: "Keep Crest Up to Date",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [],
        widgetStatus: "Permission required",
        widgetActions: [SidebarWidgetAction.DeclineAutomaticChecks, SidebarWidgetAction.CheckAutomatically]);

    /// The feed is being read.
    public static readonly UpdateStep Checking = new(name: "checking", title: "Checking for Updates",
        showsStatus: true, isWorking: true, isTransferring: false, offers: [],
        widgetStatus: "Checking", widgetCanHide: true, widgetShowsMessage: false, widgetActions: [SidebarWidgetAction.CancelUpdate]);

    /// The feed offers a newer build.
    public static readonly UpdateStep Available = new(name: "available", title: "Update Available",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [UpdateCommand.Install],
        widgetStatus: "Ready to download", widgetCanHide: true, usesReleaseTitle: true,
        widgetActions: [SidebarWidgetAction.SkipUpdate, SidebarWidgetAction.ViewRelease, SidebarWidgetAction.DownloadUpdate]);

    /// The offered build is downloading.
    public static readonly UpdateStep Downloading = new(name: "downloading", title: "Downloading Update",
        showsStatus: true, isWorking: true, isTransferring: true, offers: [],
        widgetStatus: "Downloading", widgetCanHide: true, widgetShowsMessage: false,
        widgetActions: [SidebarWidgetAction.CancelUpdate]);

    /// The downloaded build is being prepared.
    public static readonly UpdateStep Extracting = new(name: "extracting", title: "Preparing Update",
        showsStatus: true, isWorking: true, isTransferring: true, offers: [],
        widgetStatus: "Preparing", widgetCanHide: true, widgetShowsMessage: false);

    /// The build is prepared and installs when Crest relaunches.
    public static readonly UpdateStep ReadyToInstall = new(name: "readyToInstall", title: "Ready to Install",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [],
        widgetStatus: "Ready to install", widgetCanHide: true,
        widgetActions: [SidebarWidgetAction.SkipUpdate, SidebarWidgetAction.RestartToUpdate]);

    /// The build is installing.
    public static readonly UpdateStep Installing = new(name: "installing", title: "Installing Update",
        showsStatus: true, isWorking: true, isTransferring: false, offers: [],
        widgetStatus: "Installing", widgetCanHide: true, widgetActions: [SidebarWidgetAction.RetryInstallation]);

    /// The feed offers nothing newer.
    public static readonly UpdateStep UpToDate = new(name: "upToDate", title: "Crest Is Up to Date",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [UpdateCommand.Dismiss],
        widgetStatus: "Up to date", widgetActions: [SidebarWidgetAction.DismissUpdate]);

    /// The check or the install did not go through, for the reason the updater gives.
    public static readonly UpdateStep Failed = new(name: "failed", title: "Update Check Failed",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [UpdateCommand.Dismiss],
        widgetStatus: "Update error", widgetActions: [SidebarWidgetAction.DismissUpdate]);

    /// The new build is installed.
    public static readonly UpdateStep Installed = new(name: "installed", title: "Update Installed",
        showsStatus: true, isWorking: false, isTransferring: false, offers: [UpdateCommand.Dismiss],
        widgetStatus: "Installed", widgetActions: [SidebarWidgetAction.DismissUpdate]);

    /// Updates cannot run in this build at all.
    public static readonly UpdateStep Unavailable = new(name: "unavailable", title: "Software Update Unavailable",
        showsStatus: true, isWorking: false, isTransferring: false, offers: []);

    /// Every step, in the order an update moves through them.
    public static IReadOnlyList<UpdateStep> All { get; } = [
        Idle, Permission, Checking, Available, Downloading, Extracting, ReadyToInstall, Installing, UpToDate, Failed,
        Installed, Unavailable,
    ];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the settings call the step.
    [Localized]
    public string Title { get; }

    /// Whether the settings show the step, its title, detail and commands, as
    /// every step but Idle has; while nothing is under way they offer their
    /// own `UpdateCommand.Check` alone, as `BrowserSoftwareUpdateSettingsSection`
    /// does.
    public bool ShowsStatus { get; }

    /// Whether the settings show that work is under way.
    public bool IsWorking { get; }

    /// Whether bytes are moving, so a measured progress has something to measure.
    public bool IsTransferring { get; }

    /// The commands the settings offer in this step, in the order they show.
    public IReadOnlyList<UpdateCommand> Offers { get; }

    /// Where the update stands in a word or two, beside the sidebar card's
    /// progress, or null for a step the sidebar shows no card for.
    [Localized]
    public string? WidgetStatus { get; }

    internal bool WidgetCanHide { get; }
    internal bool WidgetShowsMessage { get; }

    /// Whether the offered release's own title, when it has one, stands in for
    /// the step's.
    public bool UsesReleaseTitle { get; }

    /// What the sidebar card can offer in this step, in the order it shows.
    internal IReadOnlyList<SidebarWidgetAction> WidgetActions { get; }

    #endregion

    #region Constructors

    private UpdateStep(string name, string title, bool showsStatus, bool isWorking, bool isTransferring,
        IReadOnlyList<UpdateCommand> offers, string? widgetStatus = null, bool widgetCanHide = false,
        bool widgetShowsMessage = true, bool usesReleaseTitle = false,
        IReadOnlyList<SidebarWidgetAction>? widgetActions = null) {
        Name = name;
        Title = title;
        ShowsStatus = showsStatus;
        IsWorking = isWorking;
        IsTransferring = isTransferring;
        Offers = offers;
        WidgetStatus = widgetStatus;
        WidgetCanHide = widgetCanHide;
        WidgetShowsMessage = widgetShowsMessage;
        UsesReleaseTitle = usesReleaseTitle;
        WidgetActions = widgetActions ?? [];
    }

    #endregion

    #region Actions - Lookup

    public static UpdateStep? Named(string? name) => All.FirstOrDefault(step => step.Name == name);

    #endregion
}
