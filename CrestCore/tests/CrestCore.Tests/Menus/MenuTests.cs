using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// The authorization and ownership contracts of the menus the core answers
/// and the choices `ChooseMenuEntry` runs: a locked Space or a private
/// workspace is never offered what it may not do and ignores it when sent; a
/// row the core marks enabled runs, and one it dims changes nothing or says
/// why; only the rows that announce a refusal do; a row acting on a sidebar
/// selection asks the window to select exactly what it leaves; a download's
/// menu does what the row's own controls do; and a row a platform capability
/// gates is absent where the platform lacks it.
public sealed class MenuTests {
    #region Types

    /// A device showing a Space with open, pinned and saved tabs, a split, a
    /// folder and a group of the open tabs, a saved folder, a loaded page, a
    /// saved site permission, downloads preparing, blocked and finished, a
    /// second Space and a manual setup, in one window.
    private sealed class MenuFixture : IDisposable {
        public required TestDevice Device { get; init; }
        public required Guid Window { get; init; }
        public required Guid Space { get; init; }
        public required Guid OtherSpace { get; init; }
        public required Guid Profile { get; init; }
        public required Guid Shown { get; init; }
        public required Guid Second { get; init; }
        public required Guid Third { get; init; }
        public required Guid Filed { get; init; }
        public required Guid Grouped { get; init; }
        public required Guid Pinned { get; init; }
        public required Guid Saved { get; init; }
        public required Guid Folder { get; init; }
        public required Guid Group { get; init; }
        public required Guid SavedFolder { get; init; }
        public required Guid Split { get; init; }
        public required Guid Page { get; init; }
        public required Guid PermissionRecord { get; init; }
        public required Guid SetupSpace { get; init; }
        public required Guid Preparing { get; init; }
        public required Guid Blocked { get; init; }
        public required Guid Finished { get; init; }

        public Guid Workspace => Device.Workspace;

        public static SiteOrigin Origin { get; } = new("https", "example.com", 443);

        /// The fixture on `platform`, the Mac unless named.
        public static MenuFixture Build(DevicePlatform? platform = null, RecordingEngine? binding = null,
            params EngineCapability[] capabilities) {
            var session = TwoSpaceSession();
            var device = new TestDevice(session, platform: platform);
            if (binding is not null) device.Register(binding, [EngineCapability.BeforeUnload, EngineCapability.ContentBlocking, .. capabilities]);
            var space = SpaceId(session["spaces"]![0]!);
            var saved = TabId(session["spaces"]![0]!, 0);
            var window = device.Open(space, (space, saved));
            Guid Open(TabPlacement placement, bool shows, string address) {
                var tabId = Guid.NewGuid();
                device.Send(new OpenTab(device.Workspace, window, space, tabId, new TabContent(address, null, address), placement,
                    AfterTabId: null, Shows: shows, TabOpening.Beside));
                return tabId;
            }
            var shown = Open(TabPlacement.Current, shows: true, "https://shown.example/");
            var second = Open(TabPlacement.Current, shows: false, "https://second.example/");
            var third = Open(TabPlacement.Current, shows: false, "https://third.example/");
            var filed = Open(TabPlacement.Current, shows: false, "https://filed.example/");
            var grouped = Open(TabPlacement.Current, shows: false, "https://grouped.example/");
            var pinned = Open(TabPlacement.Pinned, shows: false, "https://pinned.example/");
            device.Send(new JoinSplit(device.Workspace, window, space, third, second, Index: null));
            var folder = Guid.NewGuid();
            var group = Guid.NewGuid();
            device.Send(new CreateFolder(device.Workspace, space, folder, TabPlacement.Current, ParentId: null, "Work", Color: null,
                Symbol: null, [filed], LeavesSplits: false));
            device.Send(new CreateFolder(device.Workspace, space, group, TabPlacement.Current, ParentId: null, "Reading", Color: null,
                Symbol: null, [grouped], LeavesSplits: false, IsGroup: true));
            var page = device.ShowPage(window, space, shown, PageSnapshot.Blank with { Url = "https://shown.example/", Title = "Shown" });
            var decided = device.Send(new DecideSitePermission(space, Origin, SitePermission.Camera, Detail: null,
                SitePermissionDecision.DenyPersistently));
            device.Send(new StartSetup(device.Workspace, SetupEntry.ManualSetup));
            var added = device.Send(new AddSetupSpace(Guid.NewGuid()));
            var current = device.Authority.Current.Space(space)!;
            Guid Download(string name) {
                var downloadId = Guid.NewGuid();
                device.Send(new BeginDownload(downloadId, current.ProfileId, name, DateTimeOffset.UnixEpoch, IsAcknowledged: false));
                return downloadId;
            }
            var preparing = Download("preparing.pdf");
            var blocked = Download("blocked.pdf");
            device.Send(new BlockAutomaticDownload(blocked));
            var finished = Download("finished.pdf");
            device.Send(new SetDownloadDestination(finished, Path.Combine(Path.GetTempPath(), "finished.pdf"), "finished.pdf"));
            device.Send(new FinishDownload(finished, FinalByteCount: 1024));
            return new() {
                Device = device,
                Window = window,
                Space = space,
                OtherSpace = SpaceId(session["spaces"]![1]!),
                Profile = current.ProfileId,
                Shown = shown,
                Second = second,
                Third = third,
                Filed = filed,
                Grouped = grouped,
                Pinned = pinned,
                Saved = saved,
                Folder = folder,
                Group = group,
                SavedFolder = current.Folders.Single(candidate => candidate.Location == TabPlacement.Saved).Id,
                Split = current.Tabs.Single(tab => tab.Id == second).SplitGroupId!.Value,
                Page = page,
                PermissionRecord = decided.OfType<SitePermissionsChanged>().First().Records.Single().Id,
                SetupSpace = added.OfType<SetupDraftChanged>().Last().Draft!.Spaces.Single(candidate => candidate.IsNew).SpaceId,
                Preparing = preparing,
                Blocked = blocked,
                Finished = finished
            };
        }

        /// The window's context, naming `revision` as its selection's.
        public CommandContext Context(int? revision = null) =>
            new(Window, PageId: null, InterfaceLayoutDirection.LeftToRight, PageFacts: null, revision);

        public MenuAnswer Answer(Query<MenuAnswer> question) => Device.Query(question);

        public IReadOnlyList<Change> Choose(MenuChoice choice, int? revision = null) =>
            Device.Send(new ChooseMenuEntry(choice, Context(revision)));

        public Guid OpenPeek(Guid opener, Guid? window = null) {
            var page = Guid.NewGuid();
            Device.Send(new OpenPage(page, Workspace, Space, TabId: null, window ?? Window, TransientPresentation.Peek, opener));
            Device.Report(new PageCreated(page));
            Device.Report(new NavigationCommitted(page, "https://peek.example/", SameDocument: false));
            Device.Report(new PageStateChanged(page, PageSnapshot.Blank with { Url = "https://peek.example/" }));
            return page;
        }

        public void Dispose() => Device.Dispose();
    }

    #endregion

    #region Static Variables

    /// The fixture's tabs, each named for a menu's test.
    private static IReadOnlyList<(string Name, Func<MenuFixture, Guid> Tab)> MenuTabs { get; } = [
        ("shown", fixture => fixture.Shown), ("second", fixture => fixture.Second), ("third", fixture => fixture.Third),
        ("filed", fixture => fixture.Filed), ("grouped", fixture => fixture.Grouped), ("pinned", fixture => fixture.Pinned),
        ("saved", fixture => fixture.Saved)
    ];

    /// Every menu the core answers, asked of the fixture.
    private static IReadOnlyList<(string Name, Func<MenuFixture, Query<MenuAnswer>> Question)> MenuQuestions { get; } = [
        .. MenuTabs.Select(tab => ($"tab {tab.Name}", (Func<MenuFixture, Query<MenuAnswer>>)(fixture => new TabContextMenu(
            fixture.Workspace, fixture.Window, fixture.Space, tab.Tab(fixture), InterfaceLayoutDirection.LeftToRight, IsShared: true)))),
        ("folder", fixture => new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Folder)),
        ("group", fixture => new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Group)),
        ("saved folder", fixture => new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.SavedFolder)),
        ("selected split", fixture => new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space,
            [fixture.Second, fixture.Third], [])),
        ("selected tabs", fixture => new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space,
            [fixture.Shown, fixture.Pinned, fixture.Saved], [])),
        ("selected folder", fixture => new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [fixture.Shown],
            [fixture.Folder])),
        ("split", fixture => new SplitGroupContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Split)),
        ("header", fixture => new SpaceHeaderMenu(fixture.Workspace, fixture.Space, fixture.Context())),
        ("background", fixture => new SidebarBackgroundMenu(fixture.Workspace, fixture.Space, fixture.Context())),
        ("settings", fixture => new SpaceSettingsMenu(fixture.Workspace, fixture.Window, fixture.Space)),
        ("settings other", fixture => new SpaceSettingsMenu(fixture.Workspace, fixture.Window, fixture.OtherSpace)),
        ("page", fixture => new SpacePageMenu(fixture.Workspace, fixture.Window, fixture.Space)),
        ("crest", fixture => new SpaceGroupCrestMenu(fixture.Workspace, fixture.Window, fixture.Space)),
        ("picker crest", fixture => new SpacePickerCrestMenu(fixture.Workspace, fixture.Window, fixture.Space)),
        ("shortcut", _ => new ShortcutRowMenu(BrowserCommand.ToggleSelectedTabPinned)),
        ("numbered shortcut", _ => new ShortcutRowMenu(BrowserCommand.SelectTab1)),
        ("site permission", fixture => new SitePermissionMenu(fixture.Space, MenuFixture.Origin, SitePermission.Popups)),
        ("permission record", fixture => new SitePermissionRecordMenu(fixture.Space, fixture.PermissionRecord)),
        ("website data", fixture => new WebsiteDataMenu(fixture.Profile, Ephemeral: false, "example.com")),
        ("setup space", fixture => new SetupSpaceMenu(fixture.Workspace, fixture.SetupSpace)),
        ("peek", fixture => new PeekDestinationMenu(fixture.Workspace)),
        ("locked space", fixture => new LockedSpaceMenu(fixture.Workspace, fixture.Window, fixture.Space)),
        ("back", fixture => new NavigationHistoryMenu(fixture.Window, fixture.Page, HistoryMenuDirection.Back)),
        ("forward", fixture => new NavigationHistoryMenu(fixture.Window, fixture.Page, HistoryMenuDirection.Forward)),
        ("extension", fixture => new ExtensionActionMenu(fixture.Window, fixture.Space, EngineKind.Chromium, "reader")),
        ("preparing download", fixture => new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Preparing)),
        ("blocked download", fixture => new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Blocked)),
        ("finished download", fixture => new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Finished)),
        ("listed download", fixture => new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Finished,
            UtilitySurface.Downloads)),
        ("finished file", fixture => new DownloadFileMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Finished)),
        ("library", fixture => new LibraryMenu(fixture.Workspace, fixture.Window, fixture.Space))
    ];

    #endregion

    #region Actions - Tests

    /// Every row of every menu the core marks enabled runs in the state it
    /// was answered for without a refusal, and every row it dims changes
    /// nothing when chosen anyway, or only says why the core refuses it.
    [Fact]
    public void SidebarDismissalKeepsSavedTabsUntilAnUnloadedTabIsExplicitlyDeleted() {
        using var fixture = MenuFixture.Build(DevicePlatform.Windows);
        var device = fixture.Device;
        var workspace = fixture.Workspace;
        var space = fixture.Space;
        var window = fixture.Window;
        var query = new SidebarTabControls(workspace, window, space, []);
        SidebarTabControl? Control(Guid tabId) => device.Query(query).SingleOrDefault(control => control.TabId == tabId);
        SidebarTabActionChoice Choice(Guid tabId, SidebarTabAction action, bool middleClick = false) =>
            new(workspace, space, tabId, action, middleClick, IsNativeResident: false);

        Assert.Null(Control(fixture.Saved));
        var page = device.ShowPage(window, space, fixture.Saved, PageSnapshot.Blank with { Url = "https://saved.example/" });
        var pinnedPage = device.ShowPage(window, space, fixture.Pinned, PageSnapshot.Blank with { Url = "https://pinned.example/" });
        Assert.Same(SidebarTabAction.Unload, Control(fixture.Saved)?.Button);
        Assert.Null(Control(fixture.Pinned)?.Button);
        Assert.Same(SidebarTabAction.Unload, Control(fixture.Pinned)?.MiddleClick);
        Assert.Same(SidebarTabAction.Close, Control(fixture.Second)?.Button);

        device.Send(new SetAppPreferences(workspace, AppPreferences.Default with { UnloadedSavedTabsStay = false }));
        Assert.Empty(fixture.Choose(Choice(fixture.Saved, SidebarTabAction.Delete)));
        Assert.Contains(new PageRemoved(page), fixture.Choose(Choice(fixture.Saved, SidebarTabAction.Unload)));
        Assert.Contains(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == fixture.Saved);
        Assert.Same(SidebarTabAction.Delete, Control(fixture.Saved)?.Button);
        Assert.Empty(fixture.Choose(Choice(fixture.Saved, SidebarTabAction.Delete, middleClick: true)));
        fixture.Choose(Choice(fixture.Saved, SidebarTabAction.Delete));
        Assert.DoesNotContain(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == fixture.Saved);

        Assert.Contains(new PageRemoved(pinnedPage), fixture.Choose(Choice(fixture.Pinned, SidebarTabAction.Unload, middleClick: true)));
        Assert.Contains(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == fixture.Pinned);
        Assert.Null(Control(fixture.Pinned));
        fixture.Choose(Choice(fixture.Second, SidebarTabAction.Close));
        Assert.DoesNotContain(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == fixture.Second);
        Assert.Contains(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == fixture.Third);
    }

    /// A tab's menu shows the keys of a command only on the tab they act on,
    /// as the person set them.
    [Fact]
    public void OnlyTheShownTabsMenuShowsTheKeysThatActOnIt() {
        using var fixture = MenuFixture.Build();
        KeyCombination? Keys(Guid tabId, MenuLabel label) => fixture.Device
            .Query(new TabContextMenu(fixture.Workspace, fixture.Window, fixture.Space, tabId, InterfaceLayoutDirection.LeftToRight)).Rows
            .OfType<MenuActionRow>().Single(row => row.Title == label.Plain()).Keys;
        var pin = new KeyCombination("j", IsSpecialKey: false, ShortcutModifiers.Command | ShortcutModifiers.Option);
        fixture.Device.Send(new AssignShortcut(BrowserCommand.ToggleSelectedTabPinned, pin));
        var shown = fixture.Device.Tab(fixture.Window, fixture.Space)!.Value;
        Assert.Equal(pin, Keys(shown, MenuLabel.PinTab));
        Assert.Null(Keys(fixture.Filed, MenuLabel.PinTab));
        Assert.Null(Keys(shown, MenuLabel.RenameTab));
    }

    /// A shortcut row's menu acts on every number the row stands for, leaves
    /// it to the page to ask before a reset takes another command's keys, and
    /// offers repeating only where the platform's shell honors it.
    [Fact]
    public void AShortcutRowsMenuActsOnTheWholeRowAndOffersRepeatingOnlyWhereItIsHonored() {
        using var mac = MenuFixture.Build();
        using var windows = MenuFixture.Build(DevicePlatform.Windows);
        var question = new ShortcutRowMenu(BrowserCommand.SelectTab1);
        bool OffersRepeating(MenuFixture fixture) =>
            fixture.Answer(question).Rows.OfType<MenuToggleRow>().Any(row => row.Choice is ShortcutRepeatChoice);
        Assert.True(OffersRepeating(mac));
        Assert.False(OffersRepeating(windows));
        Assert.Empty(windows.Answer(new ShortcutRowMenu(BrowserCommand.NewTab)).Rows.OfType<MenuSubmenuRow>());

        IReadOnlyList<KeyCombination?> Keys() => [
            .. Assert.Single(windows.Answer(question).Rows.OfType<MenuSubmenuRow>()).Items.Cast<MenuActionRow>().Select(row => row.Keys)
        ];
        MenuChoice Choice(ShortcutMenuAction action) => new ShortcutMenuChoice(BrowserCommand.SelectTab1, action);
        var second = Keys()[1]!;
        windows.Choose(Choice(ShortcutMenuAction.ClearShortcut));
        Assert.Equal(new KeyCombination?[9], Keys());
        windows.Device.Send(new AssignShortcut(BrowserCommand.PrintPage, second));
        var refusal = Assert.Throws<Rejected>(() => windows.Choose(Choice(ShortcutMenuAction.ResetToDefault))).Rejection;
        Assert.Equal([BrowserCommand.PrintPage], Assert.IsType<ShortcutInUse>(refusal).Commands);
        Assert.Equal(new KeyCombination?[9], Keys());
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(false, false)]
    public void UnloadingATabWaitsForItsPeeksAnswer(bool usesSidebarControl, bool leaves) {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space);
        var otherSpace = device.Authority.Current.Space(fixture.OtherSpace);
        var sourceTab = usesSidebarControl ? fixture.Saved : fixture.Shown;
        var opener = usesSidebarControl
            ? device.ShowPage(window, space, sourceTab, PageSnapshot.Blank with { Url = "https://saved.example/" })
            : fixture.Page;
        var other = device.ShowPage(window, space, fixture.Pinned, PageSnapshot.Blank with { Url = "https://pinned.example/" });
        var peek = fixture.OpenPeek(opener);
        fixture.OpenPeek(other);
        var quickWindow = Guid.NewGuid();
        device.Send(new OpenPage(quickWindow, workspace, space, TabId: null, window, TransientPresentation.QuickWindow, opener));
        device.Report(new PageCreated(quickWindow));

        device.Send(new ShowTab(window, space, sourceTab));
        device.Send(new ShowTab(window, space, fixture.Pinned));
        device.Send(new ShowTab(window, space, sourceTab));
        Assert.DoesNotContain(binding.Commands, command => command is ClosePage);

        var changes = fixture.Choose(usesSidebarControl
            ? new SidebarTabActionChoice(workspace, space, sourceTab, SidebarTabAction.Unload, MiddleClick: false,
                IsNativeResident: false)
            : new TabMenuChoice(workspace, space, sourceTab, TabMenuAction.Unload));
        if (usesSidebarControl) {
            Assert.Equal(new CheckBeforeUnload(opener), binding.Commands[^1]);
            changes = device.Report(new BeforeUnloadAnswered(opener, Proceeds: true));
        }
        Assert.Equal(new CheckBeforeUnload(peek), binding.Commands[^1]);
        Assert.Empty(changes.OfType<PageRemoved>());
        Assert.DoesNotContain(binding.Commands, command => command is ClosePage);
        changes = device.Report(new BeforeUnloadAnswered(peek, Proceeds: leaves));
        Guid[] expected = leaves ? [opener, peek] : [];
        Assert.Equal(expected.Order(), changes.OfType<PageRemoved>().Select(change => change.PageId).Order());
        Assert.Equal(leaves, binding.Commands.Contains(new ClosePage(peek, KeepsState: false)));
        if (!leaves) Assert.Empty(changes.OfType<WindowChanged>());
        Assert.Contains(device.Authority.Current.Space(space)!.Tabs, tab => tab.Id == sourceTab);
        Assert.Equal(otherSpace, device.Authority.Current.Space(fixture.OtherSpace));
    }

    [Fact]
    public void PuttingAwayATabAsksOnlyThePeekItWouldCloseWhenAnotherWindowShowsTheOpener() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space, tab) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space, fixture.Saved);
        var opener = device.ShowPage(window, space, tab, PageSnapshot.Blank with { Url = "https://saved.example/" });
        var otherWindow = device.Open(space, (space, tab));
        var peek = fixture.OpenPeek(opener);
        fixture.OpenPeek(opener, otherWindow);

        fixture.Choose(new SidebarTabActionChoice(workspace, space, tab, SidebarTabAction.Unload, MiddleClick: false,
            IsNativeResident: false));
        Assert.Equal([new CheckBeforeUnload(peek)], binding.Commands.OfType<CheckBeforeUnload>());
        var changes = device.Report(new BeforeUnloadAnswered(peek, Proceeds: true));

        Assert.Equal([new PageRemoved(peek)], changes.OfType<PageRemoved>());
        Assert.Equal(tab, device.Tab(otherWindow, space));
    }

    [Fact]
    public void AnEngineRequestToCloseASavedTabStillAsksItsPeek() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space, tab) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space, fixture.Saved);
        var source = Guid.NewGuid();
        device.Send(new ShowTab(window, space, fixture.Shown));
        device.Unload(tab);
        device.Send(new OpenPage(source, workspace, space, tab, window, OpenerPageId: fixture.Page));
        device.Report(new PageCreated(source));
        var peek = fixture.OpenPeek(source);

        Assert.Empty(device.Report(new PageCloseRequested(source)).OfType<PageRemoved>());
        Assert.Equal([new CheckBeforeUnload(peek)], binding.Commands.OfType<CheckBeforeUnload>());
        Assert.Empty(device.Report(new BeforeUnloadAnswered(peek, Proceeds: false)).OfType<PageRemoved>());
    }

    [Fact]
    public void APeekThatStaysCancelsTheWholeMixedSelectionUnload() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space);
        var savedPage = device.ShowPage(window, space, fixture.Saved, PageSnapshot.Blank with { Url = "https://saved.example/" });
        var savedPeek = fixture.OpenPeek(savedPage);
        var currentPeek = fixture.OpenPeek(fixture.Page);
        Guid[] tabs = [fixture.Saved, fixture.Shown];
        var unload = new SelectionMenuChoice(workspace, space, new TabSelection(tabs, [], tabs), SelectionMenuAction.Unload);

        Assert.Empty(fixture.Choose(unload).OfType<WindowChanged>());
        foreach (var page in new[] { savedPage, savedPeek }) {
            Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
            Assert.Empty(device.Report(new BeforeUnloadAnswered(page, Proceeds: true)).OfType<PageRemoved>());
        }
        Assert.Equal(new CheckBeforeUnload(currentPeek), binding.Commands[^1]);
        var stayed = device.Report(new BeforeUnloadAnswered(currentPeek, Proceeds: false));
        Assert.Empty(stayed.OfType<WindowChanged>());
        Assert.Empty(stayed.OfType<PlatformActionRequested>());
        Assert.Empty(binding.Commands.OfType<ClosePage>());

        fixture.Choose(unload);
        foreach (var page in new[] { savedPage, savedPeek }) device.Report(new BeforeUnloadAnswered(page, Proceeds: true));
        var left = device.Report(new BeforeUnloadAnswered(currentPeek, Proceeds: true));
        Assert.Equal(new[] { savedPage, savedPeek, fixture.Page, currentPeek }.Order(),
            left.OfType<PageRemoved>().Select(change => change.PageId).Order());
        Assert.Contains(left.OfType<PlatformActionRequested>(), change => change.Action is ClearSidebarSelection);
    }

    [Fact]
    public void BatchUnloadAsksTheIssuingWindowsPeekWhenItsSavedSourceIsGone() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space, source) =
            (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space, fixture.Saved);
        var opener = device.ShowPage(window, space, source, PageSnapshot.Blank with { Url = "https://saved.example/" });
        device.Send(new ShowTab(window, space, source));
        var issuingWindow = device.Open(space, (space, source));
        var otherWindow = device.Open(space, (space, source));
        var peek = fixture.OpenPeek(opener, issuingWindow);
        var otherPeek = fixture.OpenPeek(opener, otherWindow);
        device.Send(new ShowTab(issuingWindow, space, fixture.Second));
        device.Send(new ShowTab(otherWindow, space, fixture.Third));
        fixture.Choose(new SidebarTabActionChoice(workspace, space, source, SidebarTabAction.Unload, MiddleClick: false,
            IsNativeResident: false));
        Assert.Equal(new CheckBeforeUnload(opener), binding.Commands[^1]);
        var unloaded = device.Report(new BeforeUnloadAnswered(opener, Proceeds: true));
        Assert.Equal([new PageRemoved(opener)], unloaded.OfType<PageRemoved>());
        binding.Commands.Clear();

        Guid[] tabs = [source, fixture.Shown, fixture.Pinned];
        var unload = new SelectionMenuChoice(workspace, space, new TabSelection(tabs, [], tabs), SelectionMenuAction.Unload);
        var context = fixture.Context(revision: 7) with { WindowId = issuingWindow };
        var preparation = device.Send(new ChooseMenuEntry(unload, context));
        Assert.Empty(preparation.OfType<PageRemoved>());
        Assert.Equal([new CheckBeforeUnload(peek)], binding.Commands.OfType<CheckBeforeUnload>());
        var stayed = device.Report(new BeforeUnloadAnswered(peek, Proceeds: false));
        Assert.Empty(stayed.OfType<PlatformActionRequested>());
        Assert.Empty(stayed.OfType<TabPagePutAway>());
        Assert.Empty(binding.Commands.OfType<ClosePage>());

        device.Send(new ChooseMenuEntry(unload, context));
        var left = device.Report(new BeforeUnloadAnswered(peek, Proceeds: true));
        Assert.Equal(new[] { peek, fixture.Page }.Order(), left.OfType<PageRemoved>().Select(change => change.PageId).Order());
        Assert.Equal(source, Assert.Single(left.OfType<TabPagePutAway>()).TabId);
        Assert.Contains(new PlatformActionRequested(issuingWindow, new ClearSidebarSelection(space, 7)), left);
        Assert.DoesNotContain(binding.Commands, command => command is ClosePage close && close.PageId == otherPeek);
    }

    [Fact]
    public void AReplacementPeekNeedsItsOwnApprovalBeforeItsOpenerCanBePutAway() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var (device, workspace, window, space, tab) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space, fixture.Saved);
        var opener = device.ShowPage(window, space, tab, PageSnapshot.Blank with { Url = "https://saved.example/" });
        var peek = fixture.OpenPeek(opener);
        var unload = new SidebarTabActionChoice(workspace, space, tab, SidebarTabAction.Unload, MiddleClick: false,
            IsNativeResident: false);

        fixture.Choose(unload);
        Assert.Equal(new CheckBeforeUnload(opener), binding.Commands[^1]);
        device.Send(new ReleasePage(peek, KeepsState: false));
        var replacement = fixture.OpenPeek(opener);
        var stale = device.Report(new BeforeUnloadAnswered(opener, Proceeds: true));
        Assert.Empty(stale.OfType<PageRemoved>());

        fixture.Choose(unload);
        device.Report(new BeforeUnloadAnswered(opener, Proceeds: true));
        Assert.Equal(new CheckBeforeUnload(replacement), binding.Commands[^1]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void AnOutstandingPeekApprovalCannotUnloadAfterNavigationOrPromotion(bool navigates) {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding, EngineCapability.WorkspaceTransfer);
        var (device, workspace, window, space, opener) = (fixture.Device, fixture.Workspace, fixture.Window, fixture.Space, fixture.Page);
        var peek = fixture.OpenPeek(opener);
        var unload = new TabMenuChoice(workspace, space, fixture.Shown, TabMenuAction.Unload);

        fixture.Choose(unload);
        Assert.Equal(new CheckBeforeUnload(peek), binding.Commands[^1]);
        if (navigates) {
            device.Report(new NavigationCommitted(peek, "https://peek.example/next", SameDocument: false));
        } else {
            var promotion = Assert.Single(device.Send(new PromoteTransientPage(workspace, window, peek, space,
                TabPlacement.Current, Shows: true)).OfType<TransientPagePromoted>());
            Assert.True(promotion.AdoptsPage);
        }

        var stale = device.Report(new BeforeUnloadAnswered(peek, Proceeds: true));
        Assert.Empty(stale.OfType<PageRemoved>());
        Assert.Empty(stale.OfType<WindowChanged>());
        Assert.Empty(binding.Commands.OfType<ClosePage>());
    }

    [Fact]
    public void WindowsLockChoiceAsksToVerifyBeforeProtectingTheSpace() {
        using var windows = MenuFixture.Build(DevicePlatform.Windows);
        var choice = new SpaceMenuChoice(windows.Workspace, windows.Space, SpaceMenuAction.TurnLockOn);
        var requested = Assert.IsType<PlatformActionRequested>(Assert.Single(windows.Choose(choice)));
        var verify = Assert.IsType<VerifySpaceProtection>(requested.Action);

        Assert.Equal(windows.Window, requested.WindowId);
        Assert.Equal(windows.Space, verify.SpaceId);
        Assert.Equal(windows.Profile, verify.ProfileId);
        Assert.False(windows.Device.Authority.Current.Space(windows.Space)!.Settings.RequiresAuthentication);
        Assert.Equal(new SetSpaceAccess(windows.Workspace, windows.Space, SpaceAccessPolicy.DeviceOwnerAuthentication),
            verify.Intent);

        using var mac = MenuFixture.Build();
        mac.Choose(new SpaceMenuChoice(mac.Workspace, mac.Space, SpaceMenuAction.TurnLockOn));
        Assert.True(mac.Device.Authority.Current.Space(mac.Space)!.Settings.RequiresAuthentication);
    }

    [Fact]
    public void EveryEnabledMenuRowRunsWithoutARefusalAndEveryDimmedRowChangesNothing() {
        foreach (var (name, question) in MenuQuestions) Check(name, question, DevicePlatform.Desktop);
        Check("app menu", fixture => new AppMenu(fixture.Context()), DevicePlatform.Windows);

        void Check(string name, Func<MenuFixture, Query<MenuAnswer>> question, DevicePlatform platform) {
            var fixture = MenuFixture.Build(platform);
            try {
                var rows = Choosable(fixture.Answer(question(fixture)).Rows);
                Assert.True(rows.Count > 0, $"{name} answers rows to choose");
                for (int index = 0; index < rows.Count; index++) {
                    var (choice, isEnabled) = Choosable(fixture.Answer(question(fixture)).Rows)[index];
                    var changes = fixture.Choose(choice);
                    if (isEnabled) {
                        Assert.False(changes.Any(Announces), $"{name} row {index} ({choice}) is refused");
                    } else {
                        Assert.True(changes.All(Announces), $"{name} row {index} ({choice}) changes something while dimmed");
                    }
                    // A row that changed what the core holds is answered again in a state of its own.
                    if (changes.Any(change => change is not PlatformActionRequested)) {
                        fixture.Dispose();
                        fixture = MenuFixture.Build(platform);
                    }
                }
            } finally {
                fixture.Dispose();
            }
        }
    }

    /// A locked Space's sidebar and utility list menus answer nothing, and
    /// neither does the list of its recently closed tabs, its Settings rows
    /// leave out what needs it unlocked, and every choice it was offered
    /// unlocked changes nothing once it locks. A private workspace is
    /// offered no lock, no Sub-Space, no group to join, no extension change
    /// and nothing of another profile's downloads, and ignores each when sent
    /// anyway.
    [Fact]
    public void ALockedSpaceOrPrivateWorkspaceIsOfferedNothingItMayNotChooseAndIgnoresItWhenSent() {
        using var fixture = MenuFixture.Build();
        IReadOnlyList<Query<MenuAnswer>> sidebar = [
            new TabContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Second, InterfaceLayoutDirection.LeftToRight),
            new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Folder),
            new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [fixture.Shown, fixture.Filed], []),
            new SplitGroupContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Split),
            new SpaceHeaderMenu(fixture.Workspace, fixture.Space, fixture.Context()),
            new SidebarBackgroundMenu(fixture.Workspace, fixture.Space, fixture.Context()),
            new ExtensionActionMenu(fixture.Window, fixture.Space, EngineKind.Chromium, "reader"),
            new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Blocked),
            new DownloadRowMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Finished),
            new DownloadFileMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Finished),
            new LibraryMenu(fixture.Workspace, fixture.Window, fixture.Space)
        ];
        // A command's row runs as the command does, by the command's own rules, so
        // only the menus' own rows are the Space's to refuse.
        var unlockedChoices = sidebar.SelectMany(question => Choosable(fixture.Answer(question).Rows)).Select(row => row.Choice)
            .Where(choice => choice is not MenuCommandChoice)
            .Concat(Choosable(fixture.Answer(new SpaceSettingsMenu(fixture.Workspace, fixture.Window, fixture.Space)).Rows)
                .Select(row => row.Choice).OfType<SpaceMenuChoice>()
                .Where(choice => choice.Action == SpaceMenuAction.Rename || choice.Action == SpaceMenuAction.EditCrest))
            .ToList();
        Assert.NotEmpty(unlockedChoices);
        var recentlyClosed = new RecentlyClosedTabs(fixture.Workspace, fixture.Space);
        fixture.Device.Send(new CloseTab(fixture.Workspace, fixture.Window, fixture.Space, fixture.Grouped));
        Assert.Equal(fixture.Grouped, fixture.Device.Query(recentlyClosed)[0].Tab.Id);

        fixture.Device.Send(new SetSpaceAccess(fixture.Workspace, fixture.Space, SpaceAccessPolicy.DeviceOwnerAuthentication));
        Assert.Empty(fixture.Device.Query(recentlyClosed));
        Assert.All(sidebar, question => Assert.Empty(fixture.Answer(question).Rows));
        var lockedSettings = Actions<SpaceMenuChoice, SpaceMenuAction>(
            fixture.Answer(new SpacePageMenu(fixture.Workspace, fixture.Window, fixture.Space)), choice => choice.Action);
        Assert.DoesNotContain(SpaceMenuAction.Rename, lockedSettings);
        Assert.DoesNotContain(SpaceMenuAction.EditCrest, lockedSettings);
        Assert.DoesNotContain(SpaceMenuAction.ResetAppearance, lockedSettings);
        Assert.Contains(SpaceMenuAction.TurnLockOff, lockedSettings);
        foreach (var choice in unlockedChoices) Assert.Empty(fixture.Choose(choice));

        var privateSession = SavedSession().Document["session"]!;
        var privateWorkspace = fixture.Device.Attach(privateSession, WorkspaceKind.Private);
        var privateSpace = fixture.Device.Session(privateWorkspace).Current.Spaces[0].Id;
        var privateWindow = fixture.Device.OpenIn(privateWorkspace, privateSpace);
        var privateRows = fixture.Answer(new SpaceSettingsMenu(privateWorkspace, privateWindow, privateSpace)).Rows
            .Concat(fixture.Answer(new SidebarBackgroundMenu(privateWorkspace, privateSpace,
                fixture.Context() with { WindowId = privateWindow })).Rows).ToList();
        var privateActions = Actions<SpaceMenuChoice, SpaceMenuAction>(new MenuAnswer(privateRows), choice => choice.Action);
        Assert.DoesNotContain(SpaceMenuAction.TurnLockOn, privateActions);
        Assert.DoesNotContain(SpaceMenuAction.NewSubSpace, privateActions);
        Assert.DoesNotContain(SpaceMenuAction.NewSubSpaceHere, privateActions);
        Assert.Empty(Choosable(privateRows).Select(row => row.Choice).OfType<JoinSpaceGroupChoice>());
        var privateExtension = Actions<ExtensionMenuChoice, ExtensionMenuAction>(
            fixture.Answer(new ExtensionActionMenu(privateWindow, privateSpace, EngineKind.Chromium, "reader")), choice => choice.Action);
        Assert.DoesNotContain(ExtensionMenuAction.PinToToolbar, privateExtension);
        Assert.DoesNotContain(ExtensionMenuAction.RemoveExtension, privateExtension);
        Assert.Empty(fixture.Answer(new DownloadRowMenu(privateWorkspace, privateWindow, privateSpace, fixture.Finished)).Rows);
        Assert.Empty(fixture.Answer(new DownloadFileMenu(privateWorkspace, privateWindow, privateSpace, fixture.Finished)).Rows);
        var context = new CommandContext(privateWindow, PageId: null, InterfaceLayoutDirection.LeftToRight);
        IReadOnlyList<MenuChoice> forbidden = [
            new SpaceMenuChoice(privateWorkspace, privateSpace, SpaceMenuAction.TurnLockOn),
            new SpaceMenuChoice(privateWorkspace, privateSpace, SpaceMenuAction.NewSubSpace),
            new SpaceMenuChoice(privateWorkspace, privateSpace, SpaceMenuAction.NewSubSpaceHere),
            new JoinSpaceGroupChoice(privateWorkspace, privateSpace, privateSpace),
            new ExtensionMenuChoice(privateSpace, EngineKind.Chromium, "reader", ExtensionMenuAction.PinToToolbar),
            new DownloadMenuChoice(privateWorkspace, privateSpace, fixture.Blocked, DownloadRowAction.Remove),
            new DownloadDestinationChoice(privateWorkspace, privateSpace, fixture.Finished, DownloadDestination.Open)
        ];
        foreach (var choice in forbidden) Assert.Empty(fixture.Device.Send(new ChooseMenuEntry(choice, context)));
    }

    /// Choosing a dimmed row of a selection's menu says why the core refuses
    /// it, as the Mac shows it in the selection's message; a tab's dimmed rows
    /// say nothing, as the Mac's sidebar leaves a refusal unsaid.
    [Fact]
    public void ARefusalIsAnnouncedOnlyForTheRowsThatAnnounceOne() {
        using var fixture = MenuFixture.Build();
        var splitSelection = fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space,
            [fixture.Second, fixture.Third], []));
        var pin = Choosable(splitSelection.Rows).Single(row => row.Choice is SelectionMenuChoice { Action: var action }
            && action == SelectionMenuAction.Pin);
        Assert.False(pin.IsEnabled);
        var announced = Assert.Single(fixture.Choose(pin.Choice));
        Assert.IsType<CannotPinSplit>(Assert.IsType<ShowRejectionNotice>(Assert.IsType<PlatformActionRequested>(announced).Action)
            .Rejection);

        var dimmed = Choosable(fixture.Answer(new TabContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Second,
            InterfaceLayoutDirection.LeftToRight)).Rows).Where(row => !row.IsEnabled).ToList();
        Assert.NotEmpty(dimmed);
        foreach (var row in dimmed) Assert.Empty(fixture.Choose(row.Choice));
    }

    /// Save in Folder's New Folder takes only the tab it was chosen on out of a
    /// split: a split of three goes on without it, and a split of two ends,
    /// with what was chosen for it. The New Folder of the open tabs still
    /// takes the whole split.
    [Fact]
    public void SavingASplitsTabInANewFolderLeavesTheOtherMembersWhereTheyWere() {
        (MenuChoice Choice, bool IsEnabled) Row(MenuFixture fixture, TabMenuAction action) =>
            Choosable(fixture.Answer(new TabContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Second,
                InterfaceLayoutDirection.LeftToRight)).Rows)
                .Single(row => row.Choice is TabMenuChoice choice && choice.Action == action);
        TabState Tab(MenuFixture fixture, Guid tabId) =>
            fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs.Single(tab => tab.Id == tabId);

        foreach (bool hasThirdMember in new[] { true, false }) {
            using var fixture = MenuFixture.Build();
            if (hasThirdMember) {
                fixture.Device.Send(new JoinSplit(fixture.Workspace, fixture.Window, fixture.Space, fixture.Shown, fixture.Second,
                    Index: null));
            }
            fixture.Device.Send(new CollapseSplit(fixture.Workspace, fixture.Space, fixture.Split, IsCollapsed: true));
            var row = Row(fixture, TabMenuAction.NewSavedFolder);
            Assert.True(row.IsEnabled);
            var named = Assert.IsType<BeginFolderRename>(Assert.Single(PlatformActionsIn(fixture.Choose(row.Choice))));

            var saved = Tab(fixture, fixture.Second);
            Assert.Equal((TabPlacement.Saved, named.FolderId, null), (saved.Placement, saved.FolderId, saved.SplitGroupId));
            Guid[] others = hasThirdMember ? [fixture.Third, fixture.Shown] : [fixture.Third];
            Guid? split = hasThirdMember ? fixture.Split : null;
            Assert.All(others, id => Assert.Equal((TabPlacement.Current, null, split),
                (Tab(fixture, id).Placement, Tab(fixture, id).FolderId, Tab(fixture, id).SplitGroupId)));
            Assert.Equal(hasThirdMember,
                fixture.Device.Authority.Current.Space(fixture.Space)!.SplitGroups.Any(group => group.Id == fixture.Split));
        }

        using var open = MenuFixture.Build();
        open.Choose(Row(open, TabMenuAction.NewFolder).Choice);
        Assert.NotNull(Tab(open, open.Second).FolderId);
        Assert.Equal((Tab(open, open.Second).FolderId, open.Split), (Tab(open, open.Third).FolderId, Tab(open, open.Third).SplitGroupId));
    }

    [Fact]
    public void SelectAllUsesTheScopeNamedByTheTabAndFolderMenus() {
        using var fixture = MenuFixture.Build(DevicePlatform.Windows);
        SelectAllSidebarItems Run(MenuChoice choice) {
            var action = Assert.IsType<SelectAllSidebarItems>(Assert.Single(PlatformActionsIn(fixture.Choose(choice))));
            Assert.Equal(fixture.Space, action.SpaceId);
            return action;
        }
        MenuChoice TabRow(Guid tabId) => Choosable(fixture.Answer(new TabContextMenu(fixture.Workspace, fixture.Window,
            fixture.Space, tabId, InterfaceLayoutDirection.LeftToRight)).Rows).Single(row =>
                row.Choice is TabMenuChoice choice && choice.Action == TabMenuAction.SelectAllTabs).Choice;

        var folderMenu = fixture.Answer(new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Folder));
        var folderRow = Choosable(folderMenu.Rows).Single(row => row.Choice is FolderMenuChoice choice &&
            choice.Action == FolderMenuAction.SelectAllItems);
        var tabs = SelectionRow(fixture, [fixture.Shown], [], SelectionMenuAction.SelectAllTabs);
        var acrossSections = SelectionRow(fixture, [fixture.Shown, fixture.Pinned], [], SelectionMenuAction.SelectAllTabs);
        var items = SelectionRow(fixture, [fixture.Shown], [fixture.Folder], SelectionMenuAction.SelectAllItems);

        Assert.Equal([TabPlacement.Current], Run(TabRow(fixture.Shown)).Sections);
        Assert.Equal([TabPlacement.Pinned], Run(TabRow(fixture.Pinned)).Sections);
        Assert.Equal([TabPlacement.Current], Run(tabs).Sections);
        Assert.True(Run(acrossSections).Sections!.ToHashSet().SetEquals([TabPlacement.Current, TabPlacement.Pinned]));
        Assert.Null(Run(folderRow.Choice).Sections);
        Assert.Null(Run(items).Sections);
    }

    /// A row on tabs acts on every tab inside the picked folders, and leaves
    /// the folders be. Only a group, which holds no folder, is not offered.
    [Fact]
    public void ARowOnTabsActsOnThoseInThePickedFolders() {
        using var fixture = MenuFixture.Build();
        Guid[] tabs = [fixture.Second, fixture.Third, fixture.Pinned];
        IReadOnlyList<PlatformAction> Run(SelectionMenuAction action) =>
            PlatformActionsIn(fixture.Choose(SelectionRow(fixture, tabs, [fixture.Folder], action)));
        IReadOnlyList<Guid> Filed() => [.. fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs
            .Where(tab => tab.FolderId == fixture.Folder).Select(tab => tab.Id)];

        var copied = Assert.IsType<CopyLinkUrls>(Assert.Single(Run(SelectionMenuAction.CopyLinks)));
        Assert.Equal(4, copied.Links.Count);
        Assert.Contains(copied.Links, link => link.CleanedUrl == "https://filed.example/");
        var copies = Assert.IsType<ReselectSidebarItems>(Assert.Single(Run(SelectionMenuAction.Duplicate)));
        Assert.Equal(4, copies.TabIds.Count);
        Assert.Equal([fixture.Filed], Filed());
        Run(SelectionMenuAction.SeparateSplits);
        Assert.Null(fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs.Single(tab => tab.Id == fixture.Second).SplitGroupId);
        Run(SelectionMenuAction.Pin);
        Assert.Empty(Filed());
        Assert.DoesNotContain(SelectionMenuAction.NewGroup, Actions<SelectionMenuChoice, SelectionMenuAction>(
            fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [], [fixture.SavedFolder])),
            choice => choice.Action));
    }

    /// Folders that hold no tab can still be deleted together, by a row that
    /// counts none, while what acts on their tabs stays off their menu.
    [Fact]
    public void EmptyPickedFoldersCanBeDeleted() {
        using var fixture = MenuFixture.Build();
        Guid[] picks = [Guid.NewGuid(), Guid.NewGuid()];
        foreach (var pick in picks)
            fixture.Device.Send(new CreateFolder(fixture.Workspace, fixture.Space, pick, TabPlacement.Saved, ParentId: null, "Later",
                Color: null, Symbol: null, [], LeavesSplits: false));
        var rows = fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [], picks)).Rows
            .OfType<MenuActionRow>().ToArray();

        Assert.DoesNotContain(rows, row => row.Choice is SelectionMenuChoice choice && choice.Action == SelectionMenuAction.Archive);
        var delete = Assert.Single(rows, row => row.Choice is SelectionMenuChoice choice && choice.Action == SelectionMenuAction.Delete);
        Assert.Equal(MenuLabel.Delete.Plain(), delete.Title);
        Assert.True(delete.IsEnabled);
        fixture.Choose(delete.Choice);
        Assert.DoesNotContain(fixture.Device.Authority.Current.Space(fixture.Space)!.Folders, folder => picks.Contains(folder.Id));
    }

    /// Picked folders go whole: to another Space with their tabs, or into the
    /// archive, from where one Undo puts folders and tabs back in place, a
    /// saved tab at the address it was saved with and a folder that held
    /// nothing too. What was saved comes back under new identities.
    [Fact]
    public void PickedFoldersMoveAndArchiveWholeAndOneUndoBringsThemBack() {
        using var fixture = MenuFixture.Build();
        var nested = Guid.NewGuid();
        fixture.Device.Send(new CreateFolder(fixture.Workspace, fixture.Space, nested, TabPlacement.Saved, fixture.SavedFolder, "Later",
            Color: null, Symbol: null, [], LeavesSplits: false));
        SpaceState Space(Guid spaceId) => fixture.Device.Authority.Current.Space(spaceId)!;
        string? Folder(Guid? id) => Space(fixture.Space).Folders.SingleOrDefault(folder => folder.Id == id)?.Title;
        IReadOnlyList<(string?, TabPlacement, string?, Guid?, string?)> Tabs() => [.. Space(fixture.Space).Tabs
            .Select(tab => (tab.Url, tab.Placement, Folder(tab.FolderId), tab.SplitGroupId, tab.SavedUrl))];
        IReadOnlyList<(string, TabPlacement, string?)> Folders() => [.. Space(fixture.Space).Folders
            .Select(folder => (folder.Title, folder.Location, Folder(folder.ParentId)))];
        fixture.Device.Send(new FileTabs(fixture.Workspace, fixture.Window, fixture.Space, Picking(fixture.Saved), TabPlacement.Saved,
            fixture.SavedFolder, BeforeTabId: null, BeforeFolderId: null, LeavesSplits: false));
        Guid[] picks = [fixture.SavedFolder, fixture.Folder, fixture.Group];
        var (tabs, folders, shown) = (Tabs(), Folders(), fixture.Device.Tab(fixture.Window, fixture.Space));

        var archive = SelectionRow(fixture, [fixture.Shown], picks, SelectionMenuAction.Archive);
        var held = Space(fixture.Space).Tabs.Select(tab => tab.Id).ToHashSet();
        var undo = Assert.Single(PlatformActionsIn(fixture.Choose(archive)).OfType<OfferClearUndo>());
        held.ExceptWith(Space(fixture.Space).Tabs.Select(tab => tab.Id));
        Assert.Superset(new HashSet<Guid> { fixture.Shown, fixture.Saved, fixture.Filed, fixture.Grouped }, held);
        Assert.Equal(MenuLabel.TabsArchived.WithCount(held.Count), undo.Message);
        Assert.Empty(Space(fixture.Space).Folders);
        var restored = fixture.Device.Send(new RestoreClearedTabs(fixture.Workspace, fixture.Window, fixture.Space, undo.ClearId));
        Assert.Equal(tabs, Tabs());
        Assert.Equal(folders, Folders());
        Assert.Equal([fixture.Saved], restored.OfType<TabCopied>().Select(copy => copy.SourceTabId));
        Assert.Equal(shown, fixture.Device.Tab(fixture.Window, fixture.Space));
        picks = [Space(fixture.Space).Folders.Single(folder => folder.Location.IsDurable && folder.ParentId is null).Id, fixture.Folder,
            fixture.Group];

        var menu = fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [fixture.Shown], picks));
        fixture.Choose(Assert.Single(Choosable(menu.Rows), row => row.Choice is SelectionToSpaceChoice { DestinationSpaceId: var id }
            && id == fixture.OtherSpace).Choice);
        Assert.Empty(Space(fixture.Space).Folders);
        var moved = Space(fixture.OtherSpace);
        Assert.Superset(folders.Select(folder => folder.Item1).ToHashSet(), moved.Folders.Select(folder => folder.Title).ToHashSet());
        Assert.Contains(moved.Folders, folder => folder.Title == "Later" && folder.ParentId is not null);
        Guid? Holder(Guid tabId) => moved.Tabs.Single(tab => tab.Id == tabId).FolderId;
        Assert.Null(Holder(fixture.Shown));
        Assert.Equal(moved.Folders.Single(folder => folder.Title == "Work").Id, Holder(fixture.Filed));
    }

    /// Duplicating picks selects the copies; filing them into a folder or
    /// pinning them keeps the same picks, folders too; deleting or archiving
    /// them clears the selection, and archiving then offers to take it back.
    /// Each names the revision the choice came from.
    [Fact]
    public void ActingOnASelectionAsksTheWindowToSelectExactlyWhatTheRowLeaves() {
        const int revision = 7;
        using (var fixture = MenuFixture.Build()) {
            var duplicate = SelectionRow(fixture, [fixture.Shown, fixture.Filed], [], SelectionMenuAction.Duplicate);
            var changes = fixture.Choose(duplicate, revision);
            IReadOnlyList<Guid> copies = [.. changes.OfType<TabCopied>().Select(copy => copy.CopyTabId)];
            Assert.Equal(2, copies.Count);
            var selected = Assert.IsType<ReselectSidebarItems>(Assert.Single(PlatformActionsIn(changes)));
            Assert.Equal(fixture.Space, selected.SpaceId);
            Assert.Equal(copies, selected.TabIds);
            Assert.Empty(selected.FolderIds);
            Assert.Equal(revision, selected.ExpectedRevision);
            Assert.All(copies, copy => Assert.Contains(fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs, tab => tab.Id == copy));
        }
        using (var fixture = MenuFixture.Build()) {
            var answer = fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, [fixture.Shown],
                [fixture.Folder]));
            var filing = Choosable(answer.Rows).Select(row => row.Choice).OfType<SelectionToFolderChoice>()
                .Single(choice => choice.FolderId == fixture.SavedFolder);
            var selected = Assert.IsType<ReselectSidebarItems>(Assert.Single(PlatformActionsIn(fixture.Choose(filing, revision))));
            Assert.Equal(fixture.Space, selected.SpaceId);
            Assert.Equal(revision, selected.ExpectedRevision);
            Assert.Equal([fixture.Shown], selected.TabIds);
            Assert.Equal([fixture.Folder], selected.FolderIds);
            Assert.Equal(fixture.SavedFolder,
                fixture.Device.Authority.Current.Space(fixture.Space)!.Folders.Single(folder => folder.Id == fixture.Folder).ParentId);
        }
        using (var fixture = MenuFixture.Build()) {
            var pin = SelectionRow(fixture, [fixture.Filed], [], SelectionMenuAction.Pin);
            var selected = Assert.IsType<ReselectSidebarItems>(Assert.Single(PlatformActionsIn(fixture.Choose(pin, revision))));
            Assert.Equal([fixture.Filed], selected.TabIds);
            Assert.Empty(selected.FolderIds);
            Assert.Equal(TabPlacement.Pinned,
                fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs.Single(tab => tab.Id == fixture.Filed).Placement);
        }
        using (var fixture = MenuFixture.Build()) {
            var delete = SelectionRow(fixture, [fixture.Shown, fixture.Pinned], [], SelectionMenuAction.Delete);
            Assert.Equal([new ClearSidebarSelection(fixture.Space, revision)], PlatformActionsIn(fixture.Choose(delete, revision)));
            Assert.DoesNotContain(fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs,
                tab => tab.Id == fixture.Shown || tab.Id == fixture.Pinned);
        }
        using (var fixture = MenuFixture.Build()) {
            IReadOnlyList<Guid> Tabs() => [.. fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs.Select(tab => tab.Id)];
            var before = Tabs();
            var archive = SelectionRow(fixture, [fixture.Shown, fixture.Filed], [], SelectionMenuAction.Archive);
            var archived = PlatformActionsIn(fixture.Choose(archive, revision));
            var undo = Assert.Single(archived.OfType<OfferClearUndo>());
            IReadOnlyList<PlatformAction> expected = [
                new ClearSidebarSelection(fixture.Space, revision),
                new OfferClearUndo(fixture.Space, undo.ClearId, MenuLabel.TabsArchived.WithCount(2), undo.ArchivedBy, KeepsShownTab: false)
            ];
            Assert.Equal(expected, archived);
            Assert.DoesNotContain(Tabs(), tabId => tabId == fixture.Shown || tabId == fixture.Filed);
            var after = Tabs();
            fixture.Device.Send(new RestoreClearedTabs(fixture.Workspace, fixture.Window, fixture.Space, undo.ClearId));
            Assert.Equal(before, Tabs());
            fixture.Choose(undo.ArchivedBy!, revision);
            Assert.Equal(after, Tabs());
        }
    }

    /// The sidebar's own selection rows show only where the platform's menus
    /// select, Stop Sharing only where it shares tabs, splitting where the
    /// platform splits, extension side panels only where the platform hosts
    /// them, a compact header's settings only on a compact shell, and a
    /// finished file goes only where the platform takes files; a gated row sent
    /// anyway changes nothing.
    [Fact]
    public void RowsACapabilityGatesAreAbsentOnAPlatformWithoutIt() {
        IReadOnlyList<TabMenuAction> TabActions(MenuFixture fixture) => Actions<TabMenuChoice, TabMenuAction>(fixture.Answer(
            new TabContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Shown, InterfaceLayoutDirection.LeftToRight,
                IsShared: true)), choice => choice.Action);
        IReadOnlyList<SelectionMenuAction> SelectionActions(MenuFixture fixture) => Actions<SelectionMenuChoice, SelectionMenuAction>(
            fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space,
                [fixture.Shown, fixture.Second], [])), choice => choice.Action);
        IReadOnlyList<FolderMenuAction> FolderActions(MenuFixture fixture) => Actions<FolderMenuChoice, FolderMenuAction>(
            fixture.Answer(new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Folder)), choice => choice.Action);
        IReadOnlyList<SpaceMenuAction> HeaderActions(MenuFixture fixture) => Actions<SpaceMenuChoice, SpaceMenuAction>(
            fixture.Answer(new SpaceHeaderMenu(fixture.Workspace, fixture.Space, fixture.Context())), choice => choice.Action);
        IReadOnlyList<ExtensionMenuAction> ExtensionActions(MenuFixture fixture) => Actions<ExtensionMenuChoice, ExtensionMenuAction>(
            fixture.Answer(new ExtensionActionMenu(fixture.Window, fixture.Space, EngineKind.Chromium, "reader",
                OffersSidePanel: true)), choice => choice.Action);
        IReadOnlyList<DownloadDestination> Destinations(MenuFixture fixture) => [
            .. Actions<DownloadDestinationChoice, DownloadDestination>(fixture.Answer(new DownloadRowMenu(fixture.Workspace,
                fixture.Window, fixture.Space, fixture.Finished)), choice => choice.Destination),
            .. Actions<DownloadDestinationChoice, DownloadDestination>(fixture.Answer(new DownloadFileMenu(fixture.Workspace,
                fixture.Window, fixture.Space, fixture.Finished)), choice => choice.Destination)
        ];
        MenuChoice Destination(MenuFixture fixture, DownloadDestination destination) =>
            new DownloadDestinationChoice(fixture.Workspace, fixture.Space, fixture.Finished, destination);

        using (var mac = MenuFixture.Build()) {
            var tab = TabActions(mac);
            Assert.Contains(TabMenuAction.AddToSelection, tab);
            Assert.Contains(TabMenuAction.SelectAllTabs, tab);
            Assert.Contains(TabMenuAction.StopSharing, tab);
            Assert.Contains(TabMenuAction.SplitWithCurrentTab, tab);
            Assert.Contains(SelectionMenuAction.CombineInSplitView, SelectionActions(mac));
            Assert.Contains(ExtensionMenuAction.OpenSidePanel, ExtensionActions(mac));
            Assert.Contains(FolderMenuAction.AddToSelection, FolderActions(mac));
            Assert.DoesNotContain(SpaceMenuAction.OpenSettings, HeaderActions(mac));
            Assert.Contains(DownloadDestination.RevealInFinder, Destinations(mac));
            Assert.DoesNotContain(DownloadDestination.RevealInExplorer, Destinations(mac));
            Assert.DoesNotContain(DownloadDestination.QuickLook, Destinations(mac));
            Assert.Empty(mac.Choose(Destination(mac, DownloadDestination.RevealInExplorer)));
        }
        using (var windows = MenuFixture.Build(DevicePlatform.Windows)) {
            var tab = TabActions(windows);
            Assert.Contains(TabMenuAction.AddToSelection, tab);
            Assert.Contains(TabMenuAction.SelectAllTabs, tab);
            Assert.Contains(TabMenuAction.StopSharing, tab);
            Assert.Contains(TabMenuAction.SplitWithCurrentTab, tab);
            Assert.Contains(SelectionMenuAction.CombineInSplitView, SelectionActions(windows));
            Assert.Contains(ExtensionMenuAction.OpenSidePanel, ExtensionActions(windows));
            Assert.Equal(new OpenExtensionSidePanel(windows.Space, "reader"),
                Assert.Single(PlatformActionsIn(windows.Choose(new ExtensionMenuChoice(windows.Space, EngineKind.Chromium,
                    "reader", ExtensionMenuAction.OpenSidePanel)))));
            Assert.DoesNotContain(ExtensionMenuAction.OpenSidePanel,
                Actions<ExtensionMenuChoice, ExtensionMenuAction>(windows.Answer(new ExtensionActionMenu(windows.Window,
                    windows.Space, EngineKind.Chromium, "reader")), choice => choice.Action));
            var showing = Actions<ExtensionMenuChoice, ExtensionMenuAction>(windows.Answer(new ExtensionActionMenu(windows.Window,
                windows.Space, EngineKind.Chromium, "reader", OffersSidePanel: true, ShowsSidePanel: true)), choice => choice.Action);
            Assert.Contains(ExtensionMenuAction.CloseSidePanel, showing);
            Assert.DoesNotContain(ExtensionMenuAction.OpenSidePanel, showing);
            Assert.Equal(new CloseExtensionSidePanel(windows.Space, "reader"),
                Assert.Single(PlatformActionsIn(windows.Choose(new ExtensionMenuChoice(windows.Space, EngineKind.Chromium,
                    "reader", ExtensionMenuAction.CloseSidePanel)))));
            Assert.Contains(FolderMenuAction.AddToSelection, FolderActions(windows));
            Assert.Contains(FolderMenuAction.SelectAllItems, FolderActions(windows));
            Assert.Contains(windows.Choose(new TabMenuChoice(windows.Workspace, windows.Space, windows.Shown, TabMenuAction.StopSharing)),
                change => change is PlatformActionRequested { Action: StopHostTabSharing });
            Assert.Contains(DownloadDestination.RevealInExplorer, Destinations(windows));
            Assert.Contains(DownloadDestination.Share, Destinations(windows));
            Assert.Contains(windows.Choose(Destination(windows, DownloadDestination.Share)),
                change => change is PlatformActionRequested { Action: BeginDownloadShare share }
                    && share.DownloadId == windows.Finished);
            Assert.DoesNotContain(DownloadDestination.RevealInFinder, Destinations(windows));
            Assert.Empty(windows.Choose(Destination(windows, DownloadDestination.RevealInFinder)));
        }
        using (var mobile = MenuFixture.Build(DevicePlatform.Mobile)) {
            Assert.Empty(mobile.Choose(new TabMenuChoice(mobile.Workspace, mobile.Space, mobile.Shown, TabMenuAction.StopSharing)));
            Assert.Contains(TabMenuAction.SplitWithCurrentTab, TabActions(mobile));
            Assert.Contains(SelectionMenuAction.CombineInSplitView, SelectionActions(mobile));
            Assert.Contains(ExtensionMenuAction.OpenSidePanel, ExtensionActions(mobile));
            Assert.Contains(SpaceMenuAction.OpenSettings, HeaderActions(mobile));
            Assert.Contains(DownloadDestination.QuickLook, Destinations(mobile));
            Assert.Contains(DownloadDestination.Share, Destinations(mobile));
            Assert.Contains(DownloadDestination.Files, Destinations(mobile));
            Assert.DoesNotContain(DownloadDestination.Open, Destinations(mobile));
            Assert.Empty(mobile.Choose(Destination(mobile, DownloadDestination.Open)));
        }
    }

    /// A surface leaves out what it cannot carry out: one that picks no items
    /// offers no selection rows, and one that picks by tapping starts that
    /// from the row in place of adding to a selection.
    [Fact]
    public void ASurfaceIsOfferedOnlyTheRowsItCanCarryOut() {
        using var fixture = MenuFixture.Build();
        var chip = new SidebarMenuSurface(SelectsItems: false);
        var tab = Actions<TabMenuChoice, TabMenuAction>(fixture.Answer(new TabContextMenu(fixture.Workspace, fixture.Window,
            fixture.Space, fixture.Shown, InterfaceLayoutDirection.LeftToRight, Surface: chip)), choice => choice.Action);
        TabMenuAction[] absent = [TabMenuAction.AddToSelection, TabMenuAction.SelectAllTabs];
        Assert.DoesNotContain(tab, absent.Contains);
        Assert.Contains(TabMenuAction.Close, tab);

        var folder = Actions<FolderMenuChoice, FolderMenuAction>(fixture.Answer(new FolderContextMenu(fixture.Workspace,
            fixture.Window, fixture.Space, fixture.Folder, chip)), choice => choice.Action);
        FolderMenuAction[] absentFromFolder = [FolderMenuAction.AddToSelection, FolderMenuAction.SelectAllItems];
        Assert.DoesNotContain(folder, absentFromFolder.Contains);
        Assert.Contains(FolderMenuAction.DeleteFolder, folder);

        var touch = new SidebarMenuSurface(PicksByTapping: true);
        tab = Actions<TabMenuChoice, TabMenuAction>(fixture.Answer(new TabContextMenu(fixture.Workspace, fixture.Window,
            fixture.Space, fixture.Shown, InterfaceLayoutDirection.LeftToRight, Surface: touch)), choice => choice.Action);
        Assert.Equal(TabMenuAction.Select, tab[0]);
        Assert.DoesNotContain(tab, absent.Contains);
        folder = Actions<FolderMenuChoice, FolderMenuAction>(fixture.Answer(new FolderContextMenu(fixture.Workspace,
            fixture.Window, fixture.Space, fixture.Folder, touch)), choice => choice.Action);
        Assert.Equal(FolderMenuAction.Select, folder[0]);
        Assert.DoesNotContain(folder, absentFromFolder.Contains);

        IReadOnlyList<SplitGroupMenuAction> Split(SidebarMenuSurface? surface) => Actions<SplitGroupMenuChoice, SplitGroupMenuAction>(
            fixture.Answer(new SplitGroupContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.Split, surface)),
            choice => choice.Action);
        Assert.Equal(SplitGroupMenuAction.Select, Split(touch)[0]);
        Assert.DoesNotContain(SplitGroupMenuAction.Select, Split(surface: null));

        var select = new TabMenuChoice(fixture.Workspace, fixture.Space, fixture.Shown, TabMenuAction.Select);
        Assert.Empty(fixture.Choose(select));
        Assert.Equal([new AddTabToSidebarSelection(fixture.Space, fixture.Shown)],
            PlatformActionsIn(fixture.Device.Send(new ChooseMenuEntry(select, fixture.Context(), touch))));

        IReadOnlyList<SpaceMenuAction> Header(SidebarMenuSurface? surface) => Actions<SpaceMenuChoice, SpaceMenuAction>(
            fixture.Answer(new SpaceHeaderMenu(fixture.Workspace, fixture.Space, fixture.Context(), Surface: surface)),
            choice => choice.Action);
        Assert.Equal(SpaceMenuAction.SelectTabs, Header(touch)[0]);
        Assert.DoesNotContain(SpaceMenuAction.SelectTabs, Header(surface: null));

        var pick = new SpaceMenuChoice(fixture.Workspace, fixture.Space, SpaceMenuAction.SelectTabs);
        Assert.Empty(fixture.Choose(pick));
        Assert.Equal([new BeginSidebarPicking(fixture.Space)],
            PlatformActionsIn(fixture.Device.Send(new ChooseMenuEntry(pick, fixture.Context(), touch))));
    }

    /// The Mac's Space manager shows the header's menu of every Space. The menu
    /// of one the window doesn't show gives no keys, which would act on the one
    /// it does, dims what would leave the Space manager, and makes its folder
    /// there, named in the person's language.
    [Fact]
    public void AHeaderMenuActsOnItsOwnSpace() {
        using var fixture = MenuFixture.Build();
        MenuActionRow NewTab(Guid spaceId, SidebarMenuSurface? surface = null) => fixture.Answer(new SpaceHeaderMenu(fixture.Workspace,
            spaceId, fixture.Context() with { SpaceId = spaceId }, Surface: surface)).Rows.OfType<MenuActionRow>()
            .Single(row => row.Choice == new MenuCommandChoice(BrowserCommand.NewTab));
        Assert.NotNull(NewTab(fixture.Space).Keys);
        Assert.True(NewTab(fixture.Space).IsEnabled);
        Assert.Null(NewTab(fixture.OtherSpace).Keys);
        Assert.False(NewTab(fixture.OtherSpace, new(OpensTabs: false)).IsEnabled);

        var shown = fixture.Device.Authority.Current.Space(fixture.Space);
        var asked = fixture.Context() with { SpaceId = fixture.OtherSpace, FolderTitles = new("Neuer Ordner", "Neue Gruppe") };
        var made = Assert.IsType<BeginFolderRename>(Assert.Single(PlatformActionsIn(fixture.Device.Send(new ChooseMenuEntry(
            new SpaceMenuChoice(fixture.Workspace, fixture.OtherSpace, SpaceMenuAction.NewSavedFolder), asked)))));
        Assert.Equal(fixture.OtherSpace, made.SpaceId);
        Assert.Equal("Neuer Ordner", fixture.Device.Authority.Current.Space(fixture.OtherSpace)!.Folders.Single(folder => folder.Id == made.FolderId).Title);
        Assert.Equal(shown, fixture.Device.Authority.Current.Space(fixture.Space));
    }

    /// The bar over the picks holds its five buttons whatever is picked. All
    /// are off, and do nothing when sent, while nothing is picked and once the
    /// Space locks. A saved folder alone leaves nothing to save, and still
    /// moves, archives and offers more. Saving
    /// open tabs picked beside a saved one leaves that one in its folder.
    /// Archiving picked tabs clears the selection and offers to take it back.
    [Fact]
    public void TheSelectionBarKeepsItsButtonsAndItsArchiveOffersUndo() {
        const int revision = 7;
        using var fixture = MenuFixture.Build(DevicePlatform.Mobile);
        SelectionBarAnswer Bar(IReadOnlyList<Guid> tabIds, IReadOnlyList<Guid> folderIds) {
            var bar = fixture.Device.Query(new SelectionBar(fixture.Workspace, fixture.Window, fixture.Space, tabIds, folderIds));
            Assert.Equal(5, bar.Rows.Count);
            return bar;
        }
        void ActsOnNothing(SelectionBarAnswer bar) {
            Assert.Equal(MenuLabel.SelectTabs.Plain(), bar.Title);
            Assert.All(bar.Rows.OfType<MenuSubmenuRow>(), row => Assert.False(row.IsEnabled));
            Assert.All(Choosable(bar.Rows), row => {
                Assert.False(row.IsEnabled);
                Assert.Empty(fixture.Choose(row.Choice));
            });
        }

        ActsOnNothing(Bar([], []));

        var folder = Bar([], [fixture.SavedFolder]);
        Assert.Equal(MenuLabel.ItemsSelected.WithCount(1), folder.Title);
        Assert.Equal([false, true], folder.Rows.OfType<MenuActionRow>().Select(row => row.IsEnabled));
        Assert.All(folder.Rows.OfType<MenuSubmenuRow>(), row => Assert.True(row.IsEnabled));
        bool OffersNewGroup(Guid folderId) => Choosable(Bar([], [folderId]).Rows).Single(row =>
            row.Choice is SelectionMenuChoice choice && choice.Action == SelectionMenuAction.NewGroup).IsEnabled;
        Assert.Equal(MenuLabel.TabsSelected.WithCount(1), Bar([], [fixture.Group]).Title);
        Assert.True(OffersNewGroup(fixture.Group));
        Assert.False(OffersNewGroup(fixture.SavedFolder));

        (TabPlacement, Guid?) Home(Guid tabId) {
            var tab = fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs.Single(tab => tab.Id == tabId);
            return (tab.Placement, tab.FolderId);
        }
        fixture.Device.Send(new FileTabs(fixture.Workspace, fixture.Window, fixture.Space, Picking(fixture.Saved), TabPlacement.Saved,
            fixture.SavedFolder, BeforeTabId: null, BeforeFolderId: null, LeavesSplits: false));
        var save = Assert.IsType<MenuActionRow>(Bar([fixture.Saved, fixture.Grouped], []).Rows[0]);
        Assert.True(save.IsEnabled);
        fixture.Choose(save.Choice);
        Assert.Equal((TabPlacement.Saved, null), Home(fixture.Grouped));
        Assert.Equal((TabPlacement.Saved, fixture.SavedFolder), Home(fixture.Saved));

        var tabs = Bar([fixture.Shown, fixture.Filed], []);
        Assert.Equal(MenuLabel.TabsSelected.WithCount(2), tabs.Title);
        var archive = Choosable(tabs.Rows).Single(row => row.Choice is SelectionMenuChoice choice && choice.Action == SelectionMenuAction.Archive);
        Assert.True(archive.IsEnabled);
        var archived = PlatformActionsIn(fixture.Choose(archive.Choice, revision));
        Assert.Contains(new ClearSidebarSelection(fixture.Space, revision), archived);
        Assert.Contains(archived.OfType<OfferClearUndo>(), undo => undo.Message == MenuLabel.TabsArchived.WithCount(2));

        fixture.Device.Send(new SetSpaceAccess(fixture.Workspace, fixture.Space, SpaceAccessPolicy.DeviceOwnerAuthentication));
        ActsOnNothing(Bar([fixture.Second, fixture.Third], []));
    }

    /// Unloading a mixed selection on a platform that keeps its tabs' pages
    /// itself waits for the saved tab's page, and then puts it away, names the
    /// open tabs whose pages to unload and lets the selection go together.
    [Fact]
    public void UnloadingAMixedSelectionTellsAPlatformThatKeepsItsPagesOnceTheyAgree() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Desktop, binding);
        var page = fixture.Device.ShowPage(fixture.Window, fixture.Space, fixture.Pinned,
            PageSnapshot.Blank with { Url = "https://pinned.example/" });

        var unload = SelectionRow(fixture, [fixture.Shown, fixture.Pinned], [], SelectionMenuAction.Unload);
        Assert.Empty(PlatformActionsIn(fixture.Choose(unload, 3)));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);

        var agreed = fixture.Device.Report(new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Equal(fixture.Pinned, Assert.Single(agreed.OfType<TabPagePutAway>()).TabId);
        var asked = PlatformActionsIn(agreed);
        Assert.Equal([fixture.Shown], Assert.Single(asked.OfType<UnloadHostTabs>()).TabIds);
        Assert.Equal(new ClearSidebarSelection(fixture.Space, 3), asked[^1]);
    }

    /// A folder that took another tab while its pages were asked keeps that
    /// tab, whose page never agreed.
    [Fact]
    public void AClosingRowClosesOnlyTheTabsWhosePagesItAsked() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Desktop, binding);
        var (workspace, space, folder) = (fixture.Workspace, fixture.Space, fixture.Folder);
        var page = fixture.Device.ShowPage(fixture.Window, space, fixture.Filed, PageSnapshot.Blank with { Url = "https://filed.example/" });

        fixture.Choose(new FolderMenuChoice(workspace, space, folder, FolderMenuAction.ArchiveTabs));
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);
        fixture.Choose(new TabToFolderChoice(workspace, space, fixture.Shown, folder));
        fixture.Device.Report(new BeforeUnloadAnswered(page, Proceeds: true));

        var tabs = fixture.Device.Authority.Current.Space(space)!.Tabs.Select(tab => tab.Id).ToHashSet();
        Assert.DoesNotContain(fixture.Filed, tabs);
        Assert.Contains(fixture.Shown, tabs);
    }

    /// Archiving a folder's tabs again after an Undo takes the tabs it took
    /// before, and leaves one filed in the folder since.
    [Fact]
    public void ArchivingAFoldersTabsAgainLeavesATabFiledSince() {
        using var fixture = MenuFixture.Build();
        var (workspace, space, folder) = (fixture.Workspace, fixture.Space, fixture.Folder);
        HashSet<Guid> Tabs() => [.. fixture.Device.Authority.Current.Space(space)!.Tabs.Select(tab => tab.Id)];
        var archived = Assert.Single(PlatformActionsIn(fixture.Choose(new FolderMenuChoice(workspace, space, folder,
            FolderMenuAction.ArchiveTabs))).OfType<OfferClearUndo>());
        Assert.DoesNotContain(fixture.Filed, Tabs());
        fixture.Device.Send(new RestoreClearedTabs(workspace, fixture.Window, space, archived.ClearId));
        fixture.Choose(new TabToFolderChoice(workspace, space, fixture.Shown, folder));

        var again = Assert.Single(PlatformActionsIn(fixture.Choose(archived.ArchivedBy!)).OfType<OfferClearUndo>());
        Assert.DoesNotContain(fixture.Filed, Tabs());
        Assert.Contains(fixture.Shown, Tabs());
        Assert.Equal(archived.Message, again.Message);
        Assert.NotEqual(archived.ClearId, again.ClearId);
    }

    /// A saved folder's header button unloads its loaded tabs together and
    /// keeps them saved; the folder's menu doesn't list it, as on the Mac.
    [Fact]
    public void SavedFolderHeaderUnloadsItsLoadedTabsTogether() {
        var binding = new RecordingEngine();
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, binding);
        var savedTabInFolder = fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs
            .First(tab => tab.FolderId == fixture.SavedFolder).Id;
        var page = fixture.Device.ShowPage(fixture.Window, fixture.Space, savedTabInFolder,
            PageSnapshot.Blank with { Url = "https://saved.example/", Title = "Saved" });

        var menu = fixture.Answer(new FolderContextMenu(fixture.Workspace, fixture.Window, fixture.Space, fixture.SavedFolder));
        Assert.DoesNotContain(menu.Rows.OfType<MenuActionRow>(),
            row => row.Choice is FolderMenuChoice { Action: var action } && action == FolderMenuAction.UnloadAllTabs);

        var unload = new FolderMenuChoice(fixture.Workspace, fixture.Space, fixture.SavedFolder, FolderMenuAction.UnloadAllTabs);
        Assert.Empty(fixture.Choose(unload).OfType<TabPagePutAway>());
        Assert.Equal(new CheckBeforeUnload(page), binding.Commands[^1]);

        var canceled = fixture.Device.Report(new BeforeUnloadAnswered(page, Proceeds: false));
        Assert.Empty(canceled.OfType<TabPagePutAway>());

        Assert.Empty(fixture.Choose(unload).OfType<TabPagePutAway>());
        var allowed = fixture.Device.Report(new BeforeUnloadAnswered(page, Proceeds: true));
        Assert.Contains(allowed.OfType<TabPagePutAway>(), putAway => putAway.TabId == savedTabInFolder);
        Assert.Contains(fixture.Device.Authority.Current.Space(fixture.Space)!.Tabs, tab => tab.Id == savedTabInFolder);
    }

    /// A page's navigation history menu lists at most 12 valid entries nearest
    /// first, titling blank entries by host, and falls back to its empty note
    /// when there are none.
    [Fact]
    public void NavigationHistoryMenuLimitsEntriesAndFallsBackToHost() {
        using var fixture = MenuFixture.Build(DevicePlatform.Windows);
        var entries = Enumerable.Range(1, 15)
            .Select(index => new PageHistoryEntry(Guid.NewGuid(), $"https://site-{index}.example/path",
                index == 15 ? "   " : $"Page {index}"))
            .Append(new PageHistoryEntry(Guid.NewGuid(), "https://current.example/", "Current"))
            .ToList();
        fixture.Device.Report(new PageHistoryReported(fixture.Page, entries, Current: 15));

        var back = fixture.Answer(new NavigationHistoryMenu(fixture.Window, fixture.Page, HistoryMenuDirection.Back));
        var items = back.Rows.OfType<MenuActionRow>().Where(row => row.Choice is HistoryEntryChoice).ToList();
        Assert.Equal(12, items.Count);
        Assert.Equal(new MenuLiteralTitle("site-15.example"), items[0].Title);
        Assert.Equal(new MenuLiteralTitle("Page 4"), items[^1].Title);

        var forward = fixture.Answer(new NavigationHistoryMenu(fixture.Window, fixture.Page, HistoryMenuDirection.Forward));
        Assert.Contains(forward.Rows.OfType<MenuNoteRow>(), note => note.Title == MenuLabel.NoLaterPages.Plain());
    }

    /// The Space switcher crest menu moves a Space left or right across the
    /// workspace's order, dimming whichever edge has no neighbor.
    [Fact]
    public void SpacePickerCrestMenuMovesSpaceLeftAndRight() {
        using var fixture = MenuFixture.Build(DevicePlatform.Windows);
        var first = fixture.Answer(new SpacePickerCrestMenu(fixture.Workspace, fixture.Window, fixture.Space));
        var left = Assert.Single(first.Rows.OfType<MenuActionRow>(),
            row => row.Choice is SpaceMenuChoice { Action: var action } && action == SpaceMenuAction.MovePickerLeft);
        var right = Assert.Single(first.Rows.OfType<MenuActionRow>(),
            row => row.Choice is SpaceMenuChoice { Action: var action } && action == SpaceMenuAction.MovePickerRight);
        Assert.False(left.IsEnabled);
        Assert.True(right.IsEnabled);

        fixture.Choose(right.Choice);
        Assert.Equal([fixture.OtherSpace, fixture.Space], fixture.Device.Authority.Current.Spaces.Select(space => space.Id));
    }

    /// A page's context menu holds Crest's rows as the Mac places them around
    /// its engine's: for a web link, Peek, Split View and the other Spaces
    /// under Open Link in, then the selection's search, led by the engine's
    /// new-tab row; each row does what it says in the window that chose it,
    /// and none is offered for an address Crest doesn't open from a page.
    /// Windows, which opens Quick Windows as the Mac does, gets the same
    /// Spaces under Open Link in.
    [Fact]
    public void PageContentMenuPlacesCrestsRowsAroundTheEnginesAsTheMacDoes() {
        const string link = "https://linked.example/path";
        static IReadOnlyList<MenuChoice> Leading(PageContentMenuAnswer answer) => [.. Choosable(answer.Leading).Select(row => row.Choice)];

        using (var mac = MenuFixture.Build()) {
            mac.Device.Send(new ShowTab(mac.Window, mac.Space, mac.Shown));
            var answer = mac.Device.Query(new PageContentMenu(mac.Window, mac.Page, link, "crest", IsMainFrame: true));
            Assert.True(answer.LeadsWithNewTab);
            Assert.Equal([
                new PageContentMenuChoice(mac.Page, link, "crest", PageContentMenuAction.Peek),
                new PageContentMenuChoice(mac.Page, link, "crest", PageContentMenuAction.SplitView),
                new PageLinkToSpaceChoice(mac.Page, link, mac.OtherSpace),
                new PageContentMenuChoice(mac.Page, link, "crest", PageContentMenuAction.SearchSelection)
            ], Leading(answer));
            Assert.Equal(MenuLabel.OpenLinkIn.Plain(), Assert.IsType<MenuSubmenuRow>(answer.Leading[2]).Title);

            var peek = Assert.IsType<PlatformActionRequested>(Assert.Single(mac.Choose(Leading(answer)[0])));
            Assert.Equal(mac.Window, peek.WindowId);
            Assert.Equal(new OpenLinkInPeek(mac.Page, link), peek.Action);
            var quick = Assert.IsType<PlatformActionRequested>(Assert.Single(mac.Choose(Leading(answer)[2])));
            Assert.Equal(new OpenQuickWindow(mac.OtherSpace, link), quick.Action);

            var other = mac.Device.Query(new PageContentMenu(mac.Window, mac.Page, "javascript:alert(1)", SelectionText: " ",
                IsMainFrame: true));
            Assert.Empty(other.Leading);
            Assert.Empty(mac.Choose(new PageContentMenuChoice(mac.Page, "javascript:alert(1)", null, PageContentMenuAction.Peek)));
        }
        using (var windows = MenuFixture.Build(DevicePlatform.Windows, new RecordingEngine())) {
            windows.Device.Send(new ShowTab(windows.Window, windows.Space, windows.Shown));
            var query = new PageContentMenu(windows.Window, windows.Page, link, SelectionText: null, IsMainFrame: true);
            var answer = windows.Device.Query(query);
            Assert.Equal([
                new PageContentMenuChoice(windows.Page, link, null, PageContentMenuAction.Peek),
                new PageContentMenuChoice(windows.Page, link, null, PageContentMenuAction.SplitView),
                new PageLinkToSpaceChoice(windows.Page, link, windows.OtherSpace)
            ], Leading(answer));
            var quick = Assert.IsType<PlatformActionRequested>(Assert.Single(
                windows.Choose(new PageLinkToSpaceChoice(windows.Page, link, windows.OtherSpace))));
            Assert.Equal(new OpenQuickWindow(windows.OtherSpace, link), quick.Action);
            Assert.Equal(new PageContentMenuChoice(windows.Page, link, null, PageContentMenuAction.BlockElement),
                Assert.Single(Choosable(answer.Trailing)).Choice);
            var iframe = windows.Device.Query(query with { IsMainFrame = false });
            Assert.Empty(iframe.Trailing);
            Assert.Equal(Leading(answer), Leading(iframe));
            windows.Device.Send(new ShowTab(windows.Window, windows.Space, windows.Filed));
            Assert.Empty(windows.Choose(Leading(answer)[0]));
            Assert.Empty(windows.Choose(new PageLinkToSpaceChoice(windows.Page, link, windows.OtherSpace)));
        }
    }

    /// A held link's menu on a touch device opens it in tabs: one of the
    /// page's Space after the page's own tab, or one the window shows in
    /// another Space. It offers nothing that opens beside the page, and nothing
    /// on a page the window doesn't show.
    [Fact]
    public void PageContentMenuOpensTabsWhereALinksMenuDoes() {
        const string link = "https://linked.example/path";
        using var phone = MenuFixture.Build(DevicePlatform.Mobile);
        phone.Device.Send(new ShowTab(phone.Window, phone.Space, phone.Shown));
        var query = new PageContentMenu(phone.Window, phone.Page, link, "crest", IsMainFrame: true);
        var answer = phone.Device.Query(query with { SelectionText = null });
        var current = new PageContentMenuChoice(phone.Page, link, null, PageContentMenuAction.CurrentSpace);
        var other = new PageLinkToSpaceChoice(phone.Page, link, phone.OtherSpace);
        Assert.Equal([current, other], Choosable(answer.Leading).Select(row => row.Choice));
        Assert.Equal(MenuLabel.OpenInOtherSpace.Plain(), Assert.IsType<MenuSubmenuRow>(answer.Leading[1]).Title);
        Assert.Empty(answer.Trailing);
        Assert.False(answer.LeadsWithNewTab);

        IReadOnlyList<TabState> Opened(Guid space) => [
            .. phone.Device.Authority.Current.Space(space)!.Tabs.Where(tab => tab.Url == link)
        ];
        phone.Choose(current);
        Assert.Single(Opened(phone.Space));
        Assert.Empty(phone.Choose(other));
        phone.Device.Send(new ShowTab(phone.Window, phone.Space, phone.Shown));
        phone.Choose(other);
        Assert.Single(Opened(phone.OtherSpace));
    }

    /// The page of a tab opened beside another from a link's menu runs on the
    /// engine of the page the link was on, though the link's site has another
    /// engine chosen for it, without the host naming that page.
    [Fact]
    public void ALinkOpenedInASplitFromAPagesMenuStaysOnThePagesEngine() {
        const string link = "https://linked.example/path";
        using var mac = MenuFixture.Build();
        mac.Device.Register(EngineKind.Chromium);
        mac.Device.Send(new ChooseSiteEngine(mac.Space, new("https", "linked.example", 443), EngineKind.Chromium));
        mac.Device.Send(new ShowTab(mac.Window, mac.Space, mac.Shown));
        mac.Choose(new PageContentMenuChoice(mac.Page, link, null, PageContentMenuAction.SplitView));
        var tab = mac.Device.Authority.Current.Space(mac.Space)!.Tabs.Single(held => held.Url == link).Id;
        var opened = mac.Device.Send(new OpenPage(Guid.NewGuid(), mac.Workspace, mac.Space, tab, mac.Window));
        Assert.Equal(EngineKind.WebKit, Assert.Single(opened.OfType<PageOpened>()).Page.Engine);
    }

    /// A platform without a menu bar gets the Mac's menu bar folded into one
    /// menu: the application's rows first, ending with Quit Crest, which asks
    /// the window to quit, then each menu of commands as a
    /// submenu with Edit after File and Window after the rest, full screen
    /// ending View and named for the window's state, and Getting Started
    /// last. Its standard rows ask the window to do what they say; the Mac,
    /// whose menu bar holds them, gets none and ignores one sent anyway.
    [Fact]
    public void EditablePageSpellingMenuSharesTheDevicePreference() {
        using var fixture = MenuFixture.Build(DevicePlatform.Windows, new RecordingEngine());
        fixture.Device.Send(new ShowTab(fixture.Window, fixture.Space, fixture.Shown));
        var query = new PageContentMenu(fixture.Window, fixture.Page, LinkUrl: null, SelectionText: null,
            IsMainFrame: true, CanCheckSpelling: true);

        MenuToggleRow Spelling() => Assert.IsType<MenuToggleRow>(
            Assert.Single(Assert.Single(fixture.Device.Query(query).Trailing.OfType<MenuSubmenuRow>()).Items));

        var off = Spelling();
        Assert.False(off.IsChecked);
        fixture.Choose(off.Choice);

        Assert.True(fixture.Device.Query(new AppPreferencesOf(fixture.Workspace)).ChecksSpelling);
        Assert.True(Spelling().IsChecked);
        Assert.DoesNotContain(fixture.Device.Query(query with { CanCheckSpelling = false }).Trailing,
            row => row is MenuSubmenuRow);
    }

    [Fact]
    public void AppMenuFoldsTheMenuBarIntoOneMenuOnAPlatformWithoutOne() {
        using (var windows = MenuFixture.Build(DevicePlatform.Windows)) {
            var rows = windows.Answer(new AppMenu(windows.Context(), IsFullScreen: true, IsMaximized: true)).Rows;
            var titles = rows.Select(row => row switch {
                MenuActionRow action => action.Title,
                MenuSubmenuRow submenu => submenu.Title,
                _ => null
            }).ToList();
            Assert.Equal([
                AppMenuAction.About.Label.Plain(), AppMenuAction.CheckForUpdates.Label.Plain(), null,
                AppMenuAction.Settings.Label.Plain(), null, MenuLabel.QuitCrest.Plain(), null,
                new MenuShortcutMenuTitle(ShortcutMenu.File), MenuLabel.Edit.Plain(),
                .. ShortcutMenu.All.Skip(1).Select(menu => (MenuTitle?)new MenuShortcutMenuTitle(menu)),
                MenuLabel.Window.Plain(), null, AppMenuAction.GettingStarted.Label.Plain()
            ], titles);
            MenuSubmenuRow Submenu(MenuTitle title) => rows.OfType<MenuSubmenuRow>().Single(row => row.Title == title);
            Assert.Equal(MenuLabel.ExitFullScreen.Plain(),
                Assert.IsType<MenuActionRow>(Submenu(new MenuShortcutMenuTitle(ShortcutMenu.View)).Items[^1]).Title);
            Assert.Contains(Submenu(MenuLabel.Window.Plain()).Items,
                row => row is MenuActionRow { Choice: StandardMenuChoice { Action: var action } } zoom
                    && action == StandardMenuAction.Zoom && zoom.Title == MenuLabel.Restore.Plain());

            var copy = Assert.IsType<PlatformActionRequested>(Assert.Single(windows.Choose(new StandardMenuChoice(StandardMenuAction.Copy))));
            Assert.Equal(new PerformStandardMenuAction(StandardMenuAction.Copy), copy.Action);
            var quit = Assert.IsType<PlatformActionRequested>(Assert.Single(windows.Choose(new StandardMenuChoice(StandardMenuAction.Quit))));
            Assert.Equal(new PerformStandardMenuAction(StandardMenuAction.Quit), quit.Action);
        }
        using (var mac = MenuFixture.Build()) {
            Assert.Empty(mac.Answer(new AppMenu(mac.Context())).Rows);
            Assert.Empty(mac.Choose(new StandardMenuChoice(StandardMenuAction.Copy)));

            var rows = mac.Device.Query(new AppMenuReadings(mac.Context(), CanCheckForUpdates: false));
            Assert.Equal(AppMenuAction.All.Where(action => action != AppMenuAction.TranslatePage), rows.Select(row => row.Action));
            Assert.False(rows.Single(row => row.Action == AppMenuAction.CheckForUpdates).CanChoose);
            Assert.False(rows.Single(row => row.Action == AppMenuAction.StopAllAgents).CanChoose);
            var settings = Assert.IsType<PlatformActionRequested>(Assert.Single(mac.Choose(new AppMenuChoice(AppMenuAction.Settings))));
            Assert.Equal(new OpenSettings(), settings.Action);
        }
    }
    #endregion

    #region Actions - Reading menus

    /// Every row of `rows` a person can choose, submenus' too, in the order
    /// the menu shows them, with whether it is enabled.
    private static IReadOnlyList<(MenuChoice Choice, bool IsEnabled)> Choosable(IReadOnlyList<MenuRow> rows) => [
        .. rows.SelectMany(row => new[] { row }.OfType<MenuActionRow>().Select(action => (action.Choice, action.IsEnabled))
            .Concat(new[] { row }.OfType<MenuToggleRow>().Select(toggle => (toggle.Choice, toggle.IsEnabled)))
            .Concat(new[] { row }.OfType<MenuSubmenuRow>().SelectMany(submenu => Choosable(submenu.Items))))
    ];

    /// The members of the rows of `answer` whose choices are `TChoice`.
    private static IReadOnlyList<TAction> Actions<TChoice, TAction>(MenuAnswer answer, Func<TChoice, TAction> action) =>
        [.. Choosable(answer.Rows).Select(row => row.Choice).OfType<TChoice>().Select(action)];

    /// Whether `change` only asks a window to say why the core refused a row.
    private static bool Announces(Change change) => change is PlatformActionRequested { Action: ShowRejectionNotice };

    /// The choice of the row `action` of the menu of the picks `tabIds` and
    /// `folderIds`, which is enabled.
    private static MenuChoice SelectionRow(MenuFixture fixture, IReadOnlyList<Guid> tabIds, IReadOnlyList<Guid> folderIds,
        SelectionMenuAction action) {
        var row = Choosable(fixture.Answer(new SelectionContextMenu(fixture.Workspace, fixture.Window, fixture.Space, tabIds, folderIds))
            .Rows).Single(candidate => candidate.Choice is SelectionMenuChoice choice && choice.Action == action);
        Assert.True(row.IsEnabled);
        return row.Choice;
    }

    #endregion
}
