using System.Reflection;

using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// A platform keeps showing an answer until a change its question names in
/// `[RefreshedBy]` arrives, so a name left out shows only as a stale list,
/// menu or setting.
public sealed class AnswerRefreshTests {
    #region Static Variables

    public static TheoryData<string> Platforms { get; } = [DevicePlatform.Desktop.Name, DevicePlatform.Windows.Name];

    #endregion

    #region Actions - Tests

    /// Every question that names its changes is held while what it could read
    /// moves: settings, appearance and the layout, search, links, filters, downloads,
    /// tabs, Spaces, their groups and locks, pages, engines, and at last the
    /// window and the workspace going away.
    [Theory]
    [MemberData(nameof(Platforms))]
    public void NoHeldAnswerMovesWithoutAChangeItsQuestionNames(string platform) {
        using var device = new TestDevice(TwoSpaceSession(), platform: DevicePlatform.Named(platform));
        device.Register([.. EngineCapability.All.Where(capability => !capability.IsRequired && capability != EngineCapability.FeatureFlags)]);
        var workspace = device.Workspace;
        var spaces = device.Authority.Current.Spaces;
        var (space, other, profile, settings) = (spaces[0].Id, spaces[1].Id, spaces[0].ProfileId, spaces[0].Settings);
        var (window, tab) = (device.Open(space), Guid.NewGuid());
        device.Send(Opening(tab, "https://news.example/", shows: true));
        var page = device.ShowPage(window, space, tab, Showing("https://news.example/", "News"));
        device.Report(new NavigationCommitted(page, "https://news.example/", SameDocument: false));
        device.Report(new PageStateChanged(page, Showing("https://news.example/", "News")));
        var held = Held(device, window, space, profile, tab, page);
        Assert.Equal(typeof(RefreshedByAttribute).Assembly.GetTypes().Where(type => type.IsDefined(typeof(RefreshedByAttribute))).ToHashSet(),
            held.Select(answer => answer.Question).ToHashSet());

        var origin = new SiteOrigin("https", "news.example", 443);
        Send(new SetSpaceIdentity(workspace, space, "Renamed", settings.Symbol, settings.Accent),
            new SetSpaceBranding(workspace, space, SpaceHouse.Dragon.Look),
            new SetSpaceRecordRetention(workspace, space, DataRetentionCategory.Archive, DataRetention.OneYear),
            new SetSpaceDownloads(new SpaceDownloadPreferences(space, AsksWhereToSave: true, Folder: null)),
            new DecideSitePermission(space, origin, SitePermission.Camera, null, SitePermissionDecision.DenyPersistently),
            new SetAppearanceNumber(AppearanceNumber.DarkSpaceDimming, 0.6),
            new SetAppearanceSwitch(AppearanceSwitch.AllowsFloatingSidebar, false),
            new SetAppearanceSwitch(AppearanceSwitch.SidebarOnRight, true), new SetTitleBarHides(true),
            new SetAppPreferenceSwitch(workspace, AppPreferenceSwitch.OffersTranslation, false),
            new SetPaletteSourceOffered(workspace, PaletteSource.PasteAndGo, false),
            new SetPaletteSourceOffered(workspace, PaletteSource.PasteAndGo, true),
            new SetBackgroundPageActivity(BackgroundPageActivity.All[^1]),
            new SetBackgroundPageActivity(BackgroundPageActivity.All[0]),
            new SetDefaultPageZoom(1.5), new SetSiteZoom(page, "https://news.example/", 1.25),
            new UnassignShortcut(BrowserCommand.ReloadPage),
            new PlaceSiteControlTopAction(SiteControlAction.All[^1], 0),
            new ArrangeSiteControlExtensions(["reader"]));

        Send(new SetSearchSuggestions(false), new SetSearchSuggestions(true), new ChooseDefaultSearch(BuiltInSearchProvider.Bing.Name),
            new ChooseExternalLinkDestination(ExternalLinkDestination.ChosenSpace, SpaceId: null),
            new SetLinkBehavior(LinkBehavior.CleansCopiedLinks, false), new SetLinkBehavior(LinkBehavior.CleansCopiedLinks, true),
            new SetContentBlockingLevel(ContentBlockingLevel.Off), new SetContentBlockingLevel(ContentBlockingLevel.Strict),
            new SetFilterList(FilterList.EasyListItaly, true), new SetCustomFilters("||news.example^$removeparam=id"),
            new SetSiteContentBlocking(space, origin, false));

        var download = Guid.NewGuid();
        Send(new BeginDownload(download, profile, "Notes.txt", device.Clock.Now, IsAcknowledged: false),
            new SetDownloadDestination(download, Path.Combine(Path.GetTempPath(), "Notes.txt"), "Notes.txt"),
            new RecordDownloadTransfer(download, new DownloadTelemetry(400, 1000, 100, 6, IsPaused: false), 0.4),
            new AcknowledgeDownloads(profile), new CancelDownload(download, "Canceled."), new RemoveDownload(download));

        var (second, folder) = (Guid.NewGuid(), Guid.NewGuid());
        Send(new TogglePin(workspace, space, tab), new TogglePin(workspace, space, tab), Opening(second, "https://essays.example/", shows: false), new RenameTab(workspace, space, second, "Elsewhere"),
            new CreateFolder(workspace, space, folder, TabPlacement.Current, null, "Extra", FolderState.DefaultColor,
                FolderState.DefaultSymbol, [], false),
            new RenameFolder(workspace, space, folder, "Essays"), new JoinSplit(workspace, window, space, second, tab, Index: null),
            new LeaveSplit(workspace, space, second), new TogglePin(workspace, space, second),
            new DeleteTab(workspace, window, space, second), new ReopenClosedTab(workspace, window, space),
            new ShowTab(window, space, tab), new ClearHistory(workspace, space, BrowsingDataRange.AllTime));

        var (added, joined) = (Guid.NewGuid(), Guid.NewGuid());
        Send(new SetDefaultSpace(workspace, other), new ReorderSpaces(workspace, [other, space]), new ShowSpace(window, other),
            new ShowSpace(window, space), new CreateSpace(workspace, window, added), new JoinSpace(workspace, added, space),
            new SeparateSpace(workspace, added), new AddSubSpace(workspace, window, joined, space),
            new BeginDeletingSpace(workspace, window, joined, Guid.NewGuid()), new ShowSpace(window, space));

        var (first, again) = (Guid.NewGuid(), Guid.NewGuid());
        Send(new SetSpaceAccess(workspace, space, SpaceAccessPolicy.DeviceOwnerAuthentication),
            new BeginUnlockingSpace(workspace, space, first), new FinishUnlockingSpace(space, first, Authenticated: true),
            new LockSpace(space), new BeginUnlockingSpace(workspace, space, again),
            new FinishUnlockingSpace(space, again, Authenticated: true));

        device.Report(new NavigationCommitted(page, "https://news.example/next", SameDocument: false));
        device.Report(new PageStateChanged(page, Showing("https://news.example/next", "Next")));
        device.Report(new ScriptDialogOpened(Guid.NewGuid(), page,
            new ScriptDialogQuestion(JavaScriptDialogKind.Alert, "Continue?", "", "https://news.example/")));
        device.Report(new ExtensionsListed(profile, [new InstalledExtension("reader", "Reader", "1.0", "", Enabled: true, Changeable: true,
            Permissions: [], FromWebStore: true, OptionsUrl: null)]));
        device.Register(EngineKind.Chromium, [.. EngineCapability.All.Where(capability => !capability.IsRequired)]);
        Send(new SelectDefaultEngine(EngineKind.Chromium), new ReleasePage(page, KeepsState: false),
            new BeginDeletingSpace(workspace, window, space, Guid.NewGuid()), new CloseWindow(window), new CloseWorkspace(workspace));

        Assert.All(held.GroupBy(answer => answer.Question),
            answers => Assert.True(answers.Any(answer => answer.HasMoved), $"Nothing here moved {answers.Key.Name}."));

        Intent Opening(Guid id, string address, bool shows) => new OpenTab(workspace, window, space, id,
            new TabContent(address, View: null, Title: null), TabPlacement.Current, AfterTabId: null, Shows: shows, TabOpening.Beside);
        void Send(params Intent[] intents) {
            foreach (var intent in intents) device.Send(intent);
        }
    }

    #endregion

    #region Actions - Fixtures

    /// An answer to every question that names its changes, about one page in
    /// one tab of one Space. A new question that names its changes joins them.
    private static IReadOnlyList<HeldAnswer> Held(TestDevice device, Guid window, Guid space, Guid profile, Guid tab, Guid page) {
        var workspace = device.Workspace;
        var now = device.Clock.Now;
        var midnight = new DateTimeOffset(now.UtcDateTime.Date, TimeSpan.Zero);
        return [
            device.Hold(new BrowsingDataClearing(workspace, space, Guid.NewGuid(), BrowsingDataRange.AllTime, BrowsingDataCategory.All)),
            device.Hold(new CanPreviewSpace(workspace, space)),
            device.Hold(new CommandReadings(ContextFor(window) with { PageFacts = new CommandPageFacts(HasDocument: true) })),
            device.Hold(new DimmedSpaces(workspace)),
            device.Hold(new DownloadBadge(profile)),
            device.Hold(new FindShortcuts("unassigned", ShortcutFilter.Everything)),
            device.Hold(new PreparedCopiedLink("https://news.example/?utm_source=mail&id=7", "News")),
            device.Hold(new PrepareSidebarLift(workspace, window, space, tab, [tab], [])),
            device.Hold(new SettingsCatalog()),
            device.Hold(new SiteControls(window, page, HasCertificate: false)),
            device.Hold(new TaskbarDownloads()),
            device.Hold(new WaitingQuestions()),
            device.Hold(new WebsiteDataRemoval(workspace, space, Guid.NewGuid())),
            device.Hold(new WindowPromptQueue(window)),
            device.Hold(new WorkspaceAllowsProtectedExport(workspace)),
            .. new[] { "", "e" }.Select(text => device.Hold(new PaletteMatches(new(window, space, tab, page, PaletteSurface.Location), text,
                new PaletteUnfiltered(), AllowsCompletion: true, Pasteboard: null, Remote: null))),
            .. UtilitySurface.All.Select(surface => device.Hold(new UtilityList(workspace, space, surface, UtilityFilter.Everything, "",
                now, midnight, midnight.AddDays(1), UtcOffsetMinutes: 0))),
            .. new[] { SettingsDestination.General, SettingsDestination.Tabs, SettingsDestination.Search, SettingsDestination.LookAndFeel,
                SettingsDestination.Links, SettingsDestination.Shortcuts, SettingsDestination.Privacy, SettingsDestination.AdBlocking,
                SettingsDestination.Advanced, SettingsDestination.FeatureFlags, SettingsDestination.MoreCustomization }
                .Select(destination => device.Hold(new SettingsPageContent(destination, workspace, OperatingSystemFeature.All, window))),
            .. new[] { SettingsSpaceTab.Browsing, SettingsSpaceTab.Privacy, SettingsSpaceTab.Extensions }
                .Select(shown => device.Hold(new SettingsSpaceTabContent(shown, workspace, space, OperatingSystemFeature.All)))
        ];
    }

    private static PageSnapshot Showing(string address, string title) => PageSnapshot.Blank with { Url = address, Title = title };

    #endregion
}
