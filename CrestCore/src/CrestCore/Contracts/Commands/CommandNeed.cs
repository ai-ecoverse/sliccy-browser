using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// What a command's needs are read against: what the window shows, the facts
/// its shell gave about the page a page's command acts on, and the place a
/// call names. A window that publishes which commands it can't run knows only
/// itself, so `Page` and `Place` are null there, and what they would say is
/// asked again where the command is.
internal sealed record CommandConditions(WindowCommandFacts Window, CommandPageFacts? Page = null, CommandPlace? Place = null);

#endregion

/// One thing a command needs before it would do anything, and why it does
/// nothing without it. A command names its needs in the order a person would
/// be told them, and it can run once each is met.
internal sealed class CommandNeed {
    #region Static Variables - Windows

    internal static readonly CommandNeed Space = InWindow(facts => facts.ShowsSpace, _ => new NoSpaceShown());

    /// A tab other than a Start Page.
    internal static readonly CommandNeed PageTab = InWindow(facts => facts.ShownTab is { IsStartPage: false }, _ => new NoPageShown());

    /// A tab among the open ones, which closing it archives.
    internal static readonly CommandNeed CurrentTab = InWindow(facts => facts.ShownTab is { Placement.IsDurable: false },
        facts => new CurrentTabsOnly(facts.ShownTabId));

    internal static readonly CommandNeed ClosedTab = InWindow(facts => facts.HasArchivedTabs, facts => new NoArchivedTabs(facts.ShownSpaceId));

    internal static readonly CommandNeed SavedAddress = InWindow(facts => facts.ShownTab is { SavedAddress: not null },
        facts => new NoSavedAddress(facts.ShownTabId));

    internal static readonly CommandNeed OtherTab = InWindow(facts => facts.StepsToTab, _ => new NoOtherTab());

    internal static readonly CommandNeed RecentTab = InWindow(facts => facts.HasRecentTab, _ => new NoRecentTab());

    internal static readonly CommandNeed OtherSpace = InWindow(facts => facts.SpaceCount > 1, _ => new NoOtherSpace());

    /// Room to pin the shown tab, which one already pinned has.
    internal static readonly CommandNeed PinnedRoom = InWindow(facts => facts.ShownTab?.IsPinned == true || facts.HasPinnedRoom,
        facts => new PinnedTabsFull(facts.PinnedCapacity, InLayout: facts.PinnedCapacity < TabPlacement.PinnedCapacity), tells: true);

    internal static readonly CommandNeed OtherTabsToClear = InWindow(facts => facts.ClearsOtherTabs,
        facts => new NoCurrentTabs(facts.ShownSpaceId));

    internal static readonly CommandNeed TabsToClear = InWindow(facts => facts.ClearsTabs, facts => new NoCurrentTabs(facts.ShownSpaceId));

    internal static readonly CommandNeed SplitCandidate = InWindow(facts => facts.HasSplitCandidate, _ => new NoSplitCandidate());

    internal static readonly CommandNeed Split = InWindow(facts => facts.SplitRoom.Count > 1, _ => new NoSplitShown());

    internal static readonly CommandNeed OpenFolder = InWindow(facts => facts.HasOpenFolder, _ => new NoOpenFolder());

    internal static readonly CommandNeed NotPrivate = InWindow(facts => !facts.IsPrivate, _ => new UnavailableWhilePrivate());

    #endregion

    #region Static Variables - Page Facts

    /// A page with a document. Until its shell says, the shown tab has one
    /// unless it shows a view of Crest's own.
    internal static readonly CommandNeed WebPage = new(
        conditions => conditions.Page?.HasDocument ?? conditions.Window.ShownTab?.Surface.ShowsPage == true, _ => new NoPageShown());

    /// A page with a document, a Peek's over any tab included.
    internal static readonly CommandNeed Document = OnPage(page => page.HasDocument, new NoPageShown());

    internal static readonly CommandNeed Finding = OnPage(page => page.CanFindAgain, new NothingToFindAgain());

    internal static readonly CommandNeed OwnZoom = OnPage(page => !page.HasDeveloperViewport, new ZoomsWithViewport());

    internal static readonly CommandNeed Reader = OnPage(page => page.CanToggleReaderMode, new NothingToRead());

    internal static readonly CommandNeed ReaderClosed = OnPage(page => !page.IsReaderModeActive, new ReaderOpen());

    internal static readonly CommandNeed ToolbarRoom = OnPage(page => !page.LacksToolbarRoom, new NoToolbarRoom());

    internal static readonly CommandNeed Capture = OnPage(page => page.CanCapture, new PageNotCapturable());

    internal static readonly CommandNeed NextExtension = OnPage(page => page.CanOpenNextExtension, new NoExtensionToOpen());

    #endregion

    #region Static Variables - Places

    /// A page with an address, whether or not it could load it, a Peek's over
    /// any tab included.
    internal static readonly CommandNeed Address = new(
        conditions => conditions.Place is { } place ? place.CommandPage is { SiteAddress: not null } : ShowsPage(conditions),
        _ => new NoPageShown());

    /// Something to load again: a page with an address, or the shown tab's own
    /// even while it has none, since it was unloaded.
    internal static readonly CommandNeed Reloadable = new(
        conditions => conditions.Place is { } place ? place.CommandPage is { SiteAddress: not null } || place.ShowsTabsPage : ShowsPage(conditions),
        _ => new NoPageShown());

    /// Something to close: what stands in front of the tab, the tab itself, or
    /// the window where the platform closes one with its last tab.
    internal static readonly CommandNeed Closable = AtPlace(
        place => place.App.Device.Platform.Tabs.ClosesWindowWithLastTab || place.InFront.Any(front => front.Closing is not null)
            || !place.ClosingLeavesOnlyTheWindow, _ => new NoPageShown());

    /// The window's layout has a sidebar to show or hide, where the platform
    /// draws one.
    internal static readonly CommandNeed SidebarInLayout = AtPlace(
        place => !place.App.Device.Platform.DrawsWindowLayout || place.App.Device.Layout.Sidebar is not null, _ => new NoSidebarInLayout());

    /// A page with a document, or the Library's search in front, which finds
    /// among its own rows.
    internal static readonly CommandNeed Findable = AtPlace(
        place => place.InFront.Contains(CommandFront.LibrarySearch)
            || place.CommandPage is { HasDocument: true } page && page.Supports(EngineCapability.Find),
        place => place.CommandPage is { HasDocument: true } page
            ? new EngineLacksCapability(page.Engine.Kind, EngineCapability.Find) : new NoPageShown());

    internal static readonly CommandNeed BackEntry = AtPlace(PageHistoryDirection.Back.CanStep, _ => new NothingToGoBackTo());

    internal static readonly CommandNeed ForwardEntry = AtPlace(PageHistoryDirection.Forward.CanStep, _ => new NothingToGoForwardTo());

    internal static readonly CommandNeed Loading = AtPlace(place => place.CommandPage is { Live.IsLoading: true },
        _ => new PageNotLoading());

    internal static readonly CommandNeed PageTitle = AtPlace(place => place.CommandPage is { Live.Title.Length: > 0 },
        _ => new NoPageShown());

    internal static readonly CommandNeed Site = AtPlace(place => place.CommandPage is { ShowsSite: true }, _ => new NoSiteShown());

    /// A Space whose pages may show elsewhere, as the managed account's may not.
    internal static readonly CommandNeed PagesMayLeaveSpace = AtPlace(place => place.ShownSpace is not { IsManaged: true },
        place => new ManagedSpaceKeepsApart(place.ShownSpace!.Id));

    internal static readonly CommandNeed ShownPage = AtPlace(place => place.ShownPage is not null, _ => new NoPageShown());

    internal static readonly CommandNeed BlockingLevel = AtPlace(place => place.App.Device.ContentBlockingLevel.BlocksContent,
        _ => new ContentBlockingOff());

    /// The shown page's Space blocks, so its site can be let off and taken back.
    internal static readonly CommandNeed SpaceBlocks = AtPlace(
        place => place.ShownPage is { } page && place.App.Device.Blocks(page.Page.SpaceId, origin: null), _ => new ContentBlockingOff());

    /// The shown page is on the web, where a site is named by its origin.
    internal static readonly CommandNeed WebOrigin = AtPlace(place => place.ShownPage is { HasDocument: true, WebOrigin: not null },
        _ => new NoSiteShown());

    internal static readonly CommandNeed BlockedElements = AtPlace(
        place => place.CommandPage?.SiteAddress is { } address && new PageBlocksElements(address).Answer(place.App),
        _ => new NoBlockedElements());

    internal static readonly CommandNeed AwayFromSavedAddress = AtPlace(
        place => place is { Window: { } window, ShownSpace: { } space, ShownTab: { } tab }
            && new CanReturnToSavedAddress(place.WorkspaceId, window.Id, space.Id, tab.Id).Answer(place.App).ChangesPage,
        _ => new AtSavedAddress());

    internal static readonly CommandNeed Unlocked = AtPlace(place => !place.IsShownSpaceLocked,
        place => new SpaceLocked(place.ShownSpace?.Id ?? Guid.Empty));

    internal static readonly CommandNeed SplitRoomLeft = SplitRoom(direction => direction.LeftOffset);

    internal static readonly CommandNeed SplitRoomRight = SplitRoom(direction => direction.RightOffset);

    #endregion

    #region Variables

    private readonly Func<CommandConditions, bool> isMet;
    private readonly Func<CommandConditions, Rejection> obstacle;

    /// Whether a person who asks for the command anyway is told why it does
    /// nothing, since nothing on screen says so.
    internal bool Tells { get; }

    #endregion

    #region Constructors

    private CommandNeed(Func<CommandConditions, bool> isMet, Func<CommandConditions, Rejection> obstacle, bool tells = false) {
        this.isMet = isMet;
        this.obstacle = obstacle;
        Tells = tells;
    }

    /// A need the window's own facts meet.
    private static CommandNeed InWindow(Func<WindowCommandFacts, bool> isMet, Func<WindowCommandFacts, Rejection> obstacle, bool tells = false) =>
        new(conditions => isMet(conditions.Window), conditions => obstacle(conditions.Window), tells);

    /// A need the facts a shell gives about its page meet.
    private static CommandNeed OnPage(Func<CommandPageFacts, bool> isMet, Rejection obstacle) =>
        new(conditions => conditions.Page is not { } page || isMet(page), _ => obstacle);

    /// A need only the place a call names can meet.
    private static CommandNeed AtPlace(Func<CommandPlace, bool> isMet, Func<CommandPlace, Rejection> obstacle) =>
        new(conditions => conditions.Place is not { } place || isMet(place), conditions => obstacle(conditions.Place!));

    /// A slot the shown card can move to, on the side `offset` names in the
    /// way the window reads.
    private static CommandNeed SplitRoom(Func<InterfaceLayoutDirection, int> offset) => new(
        conditions => conditions.Place is not { } place || conditions.Window.SplitRoom.HasRoom(offset(place.LayoutDirection)),
        conditions => new NoSplitStep(conditions.Window.ShownTabId, offset(conditions.Place!.LayoutDirection)));

    #endregion

    #region Actions - Making

    /// The sidebar shows a tab at the 1-based `number`, and not only the one
    /// the window shows, unless picking that one leads out of the tab viewer.
    internal static CommandNeed TabAt(int number) => new(
        conditions => conditions.Window.TabCount >= number && (conditions.Window.NumbersReachTab || ShowsTabViewer(conditions)),
        _ => new NoOtherTab());

    /// The window can show a Space at the 1-based `number`, and not only the
    /// one it shows, unless picking that one leads out of the tab viewer.
    internal static CommandNeed SpaceAt(int number) => new(
        conditions => conditions.Window.SpaceCount >= number && (conditions.Window.SpaceCount > 1 || ShowsTabViewer(conditions)),
        _ => new NoOtherSpace());

    /// The engine of the page a page's command acts on does `capability`.
    internal static CommandNeed Engine(EngineCapability capability) => Supporting(capability, place => place.CommandPage?.Engine);

    /// The engine of the shown tab's page does `capability`, under a Peek too.
    internal static CommandNeed ShownEngine(EngineCapability capability) => Supporting(capability, place => place.ShownPage?.Engine);

    /// The engine a new page would open on does `capability`, or the shown
    /// page's where there is one.
    internal static CommandNeed WindowEngine(EngineCapability capability) =>
        Supporting(capability, place => place.ShownPage?.Engine ?? place.App.Engines.Default);

    private static CommandNeed Supporting(EngineCapability capability, Func<CommandPlace, Engine?> engine) => new(
        conditions => conditions.Place is not { } place || engine(place)?.Supports(capability) == true,
        conditions => engine(conditions.Place!) is { } lacking ? new EngineLacksCapability(lacking.Kind, capability) : new NoPageShown());

    /// A step of the page's zoom changes its size.
    internal static CommandNeed ZoomRoom(PageZoomStep step) => AtPlace(step.HasRoom, _ => new NoZoomLeft());

    #endregion

    #region Actions - Reading

    /// Whether `conditions` meet the need, as far as they say.
    internal bool IsMet(CommandConditions conditions) => isMet(conditions);

    /// What a person is told while `conditions`, which name a place, don't.
    internal Rejection Obstacle(CommandConditions conditions) => obstacle(conditions);

    private static bool ShowsTabViewer(CommandConditions conditions) => conditions.Place?.InFront.Contains(CommandFront.TabViewer) == true;

    /// Whether the shown tab shows a page, as far as the window's own facts say.
    private static bool ShowsPage(CommandConditions conditions) => conditions.Window.ShownTab?.Surface.ShowsPage == true;

    #endregion
}
