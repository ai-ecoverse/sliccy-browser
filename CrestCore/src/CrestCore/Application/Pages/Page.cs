using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// One page this device hosts: its owner, the window that hosts it, the engine
/// that hosts it, where it stands there and its live state. Its engine page
/// lives in the profile of the Space it opened in, so the page only ever moves
/// between Spaces of that profile. It may move to another engine, which
/// creates it anew in that profile.
internal sealed class Page {
    #region Static Variables

    /// How long after its document is recorded the page's visit still takes
    /// the titles the page gives itself, and how many. A page that names
    /// itself as it settles names its visit; one that later flashes news in
    /// its title, such as unread mail, leaves history alone. Its tab follows
    /// every title.
    public static readonly TimeSpan HistoryTitleWindow = TimeSpan.FromSeconds(5);
    public const int HistoryTitleChanges = 5;

    /// How long a page stays alive in view before its earlier crashes no
    /// longer count. WebKit forgets its own 30 seconds after a load finishes;
    /// this starts as the reload is asked for, so it leaves a slow load as
    /// long again. A page that stops on every reload never lasts that long.
    public static readonly TimeSpan CrashMemory = TimeSpan.FromMinutes(1);

    /// How many loads pages have been asked for, which orders them.
    private static long loads;

    #endregion

    #region Variables

    public Guid Id { get; }
    public Engine Engine { get; private set; }
    public Guid ProfileId { get; }

    public Guid WorkspaceId { get; private set; }
    public Guid SpaceId { get; private set; }

    /// The tab that owns the page, or null for a transient request's page: a
    /// Quick Window's, a Peek's, or one of its engine's own pages in Settings.
    public Guid? TabId { get; private set; }

    /// The window that hosts the page. A window that shares its pages with
    /// others shows this page without owning it.
    public Guid WindowId { get; private set; }

    /// How the page presents while it has no tab, as it opened.
    public TransientPresentation? Transient { get; }

    /// The tab whose unload releases this transient page until it is kept as a tab.
    internal Guid? UnloadsWithTab => TabId is null && PromotionDestination is null ? sourceTabId : null;

    private readonly Guid? sourceTabId;

    /// The desktop shell's handoff for this page, while the Quick Window
    /// owns it or is waiting for it. Shared read models handle adoption directly.
    internal OfferedWindowHandoff? WindowHandoff { get; set; }
    internal Guid? QuickWindowFrameId { get; set; }
    internal DateTimeOffset? QuickWindowPromotionDeadline { get; set; }
    /// The tab waiting to take this live page after its engine surface moves.
    internal (Guid WindowId, Guid TabId)? PromotionDestination { get; set; }
    /// The address a palette pick on the Start Page that keeps this page behind it loads here. The tab, while it still
    /// shows that Start Page, takes the address once the page starts loading it, and no other: a document the page
    /// starts loading on its own leaves the Start Page up. The page's first start ends the wait, whatever it loads, and
    /// so do a load of another address and a failure, unless the pick falls back to http, which the wait moves to.
    internal string? StartPageAddress { get; set; }

    /// Whether `url` is the address `StartPageAddress` names, however the engine spells it.
    internal bool IsStartPageAddress(string url) => StartPageAddress is { } picked && Canonical(picked).IsSamePage(Canonical(url));

    /// Whether the document on screen is the page `url` names, so loading it is a reload.
    internal bool Shows(string url) => DocumentAddress is { } document && new WebAddress(document).IsSamePage(new WebAddress(url));

    /// The address of the link the person last picked from the page's own menu to open in a new tab, while the page has
    /// not opened it.
    internal string? MenuLink { get; set; }

    /// The tab the person last opened from a link in the page's own menu, while no page shows it. Its page opens as one
    /// this page opened, so it runs on this page's engine.
    internal Guid? MenuLinkTab { get; set; }

    internal bool HasQuickWindowFrame => WindowHandoff is not null || QuickWindowFrameId is not null;
    internal bool IsStandaloneQuickWindow => QuickWindowFrameId == WindowId;
    internal Guid NativeWindowId => QuickWindowFrameId ?? WindowId;

    /// Whether another page opened this one: a script's window, a link to a
    /// new tab or window, a link the person followed into a new tab, Peek or
    /// split, or an extension's tab or window, whose opener is the extension.
    /// Such a page runs on its opener's engine, the site's engine choice moves
    /// it only when the person asks for an address in it, and it may close
    /// itself.
    public bool OpenedByPage { get; }

    /// The tab whose page opened this page's tab, while that tab is an open
    /// tab: a link followed into a new tab or split, or a page's own new tab.
    /// Going back from the page's first entry closes its tab and shows that
    /// one. A tab the person opened, or one saved or pinned since, has none,
    /// and neither does a page brought back across a relaunch: the link is
    /// never saved or synced.
    public Guid? OpenerTabId { get; private set; }

    public PagePhase Phase { get; private set; } = PagePhase.Opening;

    public PageState State {
        get {
            var live = Live;
            var siteControl = PublishesSiteControlDocument ? new SiteControlDocument(
                WindowId: WindowId, Revision: SiteControlRevision, Origin: SiteControlOrigin,
                WithoutCertificate: SiteConnection(origin: SiteControlOrigin, hasCertificate: false),
                WithCertificate: SiteConnection(origin: SiteControlOrigin, hasCertificate: true),
                IsErrorPage: SiteControlShowsError, ListingExtensionId: SiteControlListingExtensionId)
                : null;
            return new(Id, WorkspaceId, SpaceId, TabId, Engine.Kind, Phase, live, SiteControlDocument: siteControl, WindowId: WindowId,
                MediaDocument: Media?.Document);
        }
    }

    /// What rules and views read of the page now: what its engine last showed,
    /// how secure its document's connection is, judged from what the engine
    /// knows of it, whether it can go back or forward, and why its latest
    /// navigation failed. A failure over the document the page still shows
    /// can be left for that document, and a tab another tab opened closes
    /// back to it, so the page can go back even when its history cannot.
    public PageLiveState Live => new(ShownAddress, shown.PendingUrl, shown.Title, shown.IsLoading,
        History.CanGoBack || failure is { ReplacedDocument: false } && ShownAddress is not null || OpenerTabId is not null,
        History.CanGoForward, LeadsElsewhere ? PageSecurity.None : Security, failure, shown.Media) {
        RequestedUrl = RequestedAddress,
        DisplayedAddress = displayedAddress,
    };

    /// The page's back and forward history across the engines it moved
    /// through, as their reports and the page's moves left it.
    public PageHistory History { get; private set; } = new();

    /// The icon the engine last reported for the document the page shows.
    public PageIcon? Icon { get; private set; }

    /// What the page's engine last reported it shows, with the address the
    /// core asked it to load since.
    private PageSnapshot shown = PageSnapshot.Blank;

    /// The address of the document on screen: the one that last committed, or
    /// the one the engine reported since while the page headed nowhere. Null
    /// before the page shows one. An engine may name where a navigation is
    /// heading as the page's address before it commits, so nothing it reports
    /// meanwhile changes this.
    private string? onScreen;

    /// The address the person or Crest asked the page for, or the one it was
    /// opened for, whether the engine began that navigation, and whether it
    /// loaded since it was asked. Null once the navigation ends, or once one
    /// the page started itself takes its place.
    private (string Url, bool Began, bool Loaded)? requested;

    /// The address of a load that ended before the engine began it. The page
    /// doesn't head there, whatever its engine names, until it is asked again.
    private string? abandoned;

    /// Whether the page kept its document as a load ended before it began,
    /// until its tab has taken note.
    private bool keepsDocument;

    /// The address of the document on screen, or what the engine reports for
    /// a page that shows none yet.
    private string? ShownAddress => onScreen ?? shown.Url;

    /// The address the page was asked for while it heads there, or null. Where
    /// a page's own navigation heads is never one: the page that chose it
    /// stays on screen until the navigation commits.
    private string? RequestedAddress => shown.PendingUrl is null ? null : requested?.Url;

    /// Whether the page shows the address it was asked for over a document of
    /// another site, whose connection says nothing about that address.
    private bool LeadsElsewhere => RequestedAddress is { } url && onScreen is { } document
        && new WebAddress(url).Origin != new WebAddress(document).Origin;

    /// How secure the connection of the document on screen is.
    private PageSecurity Security => PageSecurity.Judging(shown.Security, ShownAddress);

    /// What each state the page makes read last for the address it shows, so
    /// a title, load or media change parses no address again.
    private readonly DisplayedAddress displayedAddress = new();

    /// Why the page's latest navigation failed, until another commits a new
    /// document or the page is asked to load or leave the failure.
    private PageFailure? failure;

    /// When the page was last asked to load, among every page's loads.
    private long loadedAt;

    /// The https address Crest chose for a site the person typed without a
    /// scheme, which the page's latest load heads to, with the http address
    /// that loads instead when https can't reach it. Another load, a new
    /// document or a failure forgets it.
    private (Uri Https, string Http)? httpFallback;

    /// The address of the page the document shows, as it last committed or
    /// was recorded.
    private string? documentUrl;
    private SiteOrigin? documentOrigin;

    /// The extension named by the last committed address, including same-document moves.
    private string? siteControlListingExtensionId;

    /// The Windows panel's identity includes failures that replaced the document.
    private long siteControlRevision;

    /// Whether the current document has committed but its engine has yet to report a snapshot.
    private bool awaitsSiteControlSnapshot;

    /// Whether the committed page is a replacement error document for Site Controls.
    internal bool SiteControlShowsError { get; private set; }

    /// The Windows action fence advances independently of the browsing document count.
    internal long SiteControlRevision => PublishesSiteControlDocument ? siteControlRevision : Documents;

    /// An error document never inherits the previous site's address or authority.
    internal string? SiteControlAddress => SiteControlShowsError ? null : DocumentAddress;

    /// The current listing ID both the offer and the platform's pre-dispatch check read.
    internal string? SiteControlListingExtensionId => SiteControlAddress is { } address
        ? PublishesSiteControlDocument ? siteControlListingExtensionId : new StoreListingExtension(Address: address).Recognize()
        : null;

    /// The origin of the document the panel can act on.
    internal SiteOrigin? SiteControlOrigin => SiteControlAddress is { } address
        ? PublishesSiteControlDocument ? documentOrigin : new WebAddress(address).Origin
        : null;

    internal bool HasSecureCommittedConnection => CommittedSecurity(SiteControlOrigin)?.IsSecure == true;

    /// Waits for the error page's own title instead of borrowing the previous one.
    internal string SiteControlTitle => SiteControlShowsError && !shown.Security.ErrorPage ? "" : shown.Title;

    /// Whether the platform consumes the live document and origin as an action fence.
    internal bool PublishesSiteControlDocument { get; set; }

    /// The address of the page the document shows, or null before one
    /// committed.
    public string? DocumentAddress {
        get => documentUrl;
        private set {
            if (documentUrl == value) return;
            documentUrl = value;
            if (PublishesSiteControlDocument) {
                documentOrigin = value is null ? null : new WebAddress(value).Origin;
                siteControlListingExtensionId = value is null ? null : new StoreListingExtension(Address: value).Recognize();
            }
        }
    }

    /// Whether the page has loaded nothing yet: its engine is still creating
    /// it, or created it and it neither shows a document nor heads to one.
    public bool AwaitsFirstLoad => Phase == PagePhase.Opening
        || Phase == PagePhase.Live && documentUrl is null && shown.Url is null && shown.PendingUrl is null;

    /// Whether the page is a tab another tab's page opened with no web
    /// address to load, which has loaded nothing and heads to no web page, as
    /// an engine leaves a script's new window for an app link while it hands
    /// the link over.
    internal bool IsBlankOpenedTab => OpenedByPage && OpenerTabId is not null && TabId is not null && requested is null
        && (Phase == PagePhase.Opening || Phase == PagePhase.Live && documentUrl is null && shown.Url is null
            && (shown.PendingUrl is null || new WebAddress(shown.PendingUrl).Origin is null));

    /// The document's navigation is recorded, or ended with nothing to record.
    private bool isRecorded;

    /// Whether the record the page began last is of a move within the document
    /// it showed, rather than of a document it loaded.
    public bool RecordsMove { get; private set; }

    /// The address the page brings back as Crest starts, until a document
    /// finishes in it or it loads again after a failure.
    private string? returned;

    /// Whether the record the page began last is a visit, rather than what its
    /// tab showed when Crest ended.
    public bool RecordsVisit { get; private set; } = true;

    /// The document's record, while its title follows the page's: the title
    /// it last gave the tab and history, empty when the page had none, when
    /// it was recorded, and how often its visit took a later title.
    private (string Title, DateTimeOffset At, int VisitTitles)? record;

    /// What the document on screen plays, once the page committed one, until
    /// another document takes the page. One whose renderer stopped plays nothing.
    internal MediaSession? Media { get; private set; }

    /// Whether a navigation that would replace the document began since the document committed.
    private bool isLeaving;

    /// How many documents the page has shown, so a question it answered can
    /// tell whether that document is still the one it shows.
    public long Documents { get; private set; }

    /// When the page left the screen, or null while a window shows it. Memory
    /// pressure unloads the pages off screen longest first.
    public DateTimeOffset? HiddenSince { get; private set; }

    /// Whether the page's engine last said a video of the page floats in
    /// Picture in Picture, or is about to.
    public bool ShowsPictureInPicture => Phase == PagePhase.Live && shown.Media.HasFlag(PageMediaActivity.PictureInPicture);

    /// Whether the page runs media its engine last reported: playing or
    /// audible, capturing a camera, microphone or screen, or holding a
    /// Picture in Picture window, playing or paused. Such a page stays loaded
    /// whatever memory pressure or cleanup would otherwise take.
    public bool RunsMedia => Phase == PagePhase.Live && shown.Media != PageMediaActivity.None;

    /// How many times in a row the page's renderer stopped where somebody saw
    /// it, since the page last stayed alive in view for `CrashMemory`, reached
    /// another page or was asked to load.
    private int crashes;

    /// Since when somebody has seen the page with its renderer alive, or null
    /// while nobody does.
    private DateTimeOffset? aliveInViewSince;

    /// Whether the page's renderer may have stopped in the background without
    /// a report of it yet: a system that suspends the app there reports it
    /// only once the app runs again, before or after the app says it is back.
    private bool mayHaveStoppedInBackground;

    /// The page's renderer stopped while nobody could see it, and the core
    /// brings it back once somebody can.
    public bool RecoversWhenShown { get; private set; }

    /// The address a page that moved to another engine loads once that
    /// engine has created it, and the history entry the load stands for when
    /// the page returned to one.
    private string? rehostedAddress;
    private Guid? rehostedEntry;

    /// The document whose protected media was already reported unplayable.
    private long? protectedMediaAttempt;

    /// The sites whose protected media the page already offered to play on
    /// another engine.
    private readonly HashSet<SiteOrigin> protectedMediaOffers = [];



    #endregion

    #region Constructors

    public Page(Guid id, Engine engine, Guid profileId, Guid workspaceId, Guid spaceId, Guid? tabId, Guid windowId,
        TransientPresentation? transient, bool openedByPage = false, Guid? openerTabId = null, Guid? sourceTabId = null) {
        Id = id;
        Engine = engine;
        ProfileId = profileId;
        WorkspaceId = workspaceId;
        SpaceId = spaceId;
        TabId = tabId;
        WindowId = windowId;
        Transient = transient;
        OpenedByPage = openedByPage;
        OpenerTabId = openerTabId;
        this.sourceTabId = transient?.UnloadsWithSourceTab == true ? sourceTabId : null;
    }

    #endregion

    #region Actions - Lifecycle

    /// Moves the page to `next` when it may follow the phase the page is in,
    /// and answers whether it did.
    public bool Enter(PagePhase next) {
        if (!next.Follows(Phase)) return false;
        Phase = next;
        return true;
    }

    /// Gives the page a new owner in a Space of its profile, hosted by `windowId`.
    public void Move(Guid workspaceId, Guid spaceId, Guid? tabId, Guid windowId) {
        WorkspaceId = workspaceId;
        SpaceId = spaceId;
        TabId = tabId;
        WindowId = windowId;
    }

    /// The page moves to `engine`, and `engine` opens it anew and
    /// loads `address` once it has created it. Nothing the old engine showed
    /// stays but the page's history, and the page shows itself heading to
    /// `address` at once.
    public void Rehost(Engine engine, string? address) {
        History.Leave(engine.Kind, address);
        Arrive(engine, address, load: address, entry: null);
    }

    /// The page goes back or forward to a history entry another engine held,
    /// and `engine` opens it anew, heading to `address`: restoring the
    /// history it kept, or loading `entry` afresh once it created the page.
    public void Return(Engine engine, string address, Guid? entry) =>
        Arrive(engine, address, load: entry is null ? null : address, entry);

    /// Opens the failed view again on the same engine, retaining its owner.
    public void RetryCreation(string? address) => Arrive(Engine, address, load: address, entry: null);

    /// The page opens anew on `engine`, heading to `address`, and loads
    /// `load` once created, as `entry` when it names one.
    private void Arrive(Engine engine, string? address, string? load, Guid? entry) {
        Documents++;
        Media = null;
        isLeaving = false;
        Engine = engine;
        Phase = PagePhase.Opening;
        rehostedAddress = load;
        rehostedEntry = entry;
        shown = PageSnapshot.Blank with { PendingUrl = address };
        onScreen = null;
        requested = address is null ? null : (address, Began: false, Loaded: false);
        abandoned = null;
        failure = null;
        DocumentAddress = null;
        SiteControlShowsError = false;
        isRecorded = false;
        RecordsMove = false;
        record = null;
        Icon = null;
        crashes = 0;
        RecoversWhenShown = false;
        aliveInViewSince = null;
        mayHaveStoppedInBackground = false;
    }

    /// Records the current document's protected-media probe once per document,
    /// so repeated capability probes never repeat an unplayable-media notice.
    public bool TryProtectedMediaAttempt() {
        if (protectedMediaAttempt == Documents) return false;
        protectedMediaAttempt = Documents;
        return true;
    }

    /// Records that the page offered `site`'s protected media another engine,
    /// so a site that asks on every document never repeats the offer.
    public bool TryProtectedMediaOffer(SiteOrigin site) => protectedMediaOffers.Add(site);

    /// The load the page makes now that its new engine created it, taken
    /// once: its address and the history entry it stands for, if any; null
    /// for a page that did not move, or one whose engine restores history.
    public LoadPage? TakeRehostedLoad() {
        if (rehostedAddress is not { } address) return null;
        var load = new LoadPage(Id, address, rehostedEntry);
        rehostedAddress = null;
        rehostedEntry = null;
        return load;
    }

    #endregion

    #region Actions - Navigation

    /// Gives Site Controls the snapshot's security only when it describes the committed document and origin.
    internal SiteConnectionReading SiteConnection(SiteOrigin? origin, bool hasCertificate) =>
        SiteConnectionReading.Classify(CommittedSecurity(origin), origin, hasCertificate);

    private PageSecurity? CommittedSecurity(SiteOrigin? origin) {
        if (awaitsSiteControlSnapshot || SiteControlShowsError) return null;
        bool snapshotDescribesOrigin = shown.Url == DocumentAddress
            || (shown.Url is { } address ? new WebAddress(address).Origin : null) == origin;
        return snapshotDescribesOrigin ? Security : null;
    }

    /// The engine began a navigation that will replace the document, to
    /// `url`: the one the person or Crest asked for, or one the page started
    /// itself, which takes its place. The document plays on until another
    /// commits: a download, an empty answer or a stopped load never does.
    public void Begin(string url) {
        isLeaving = true;
        abandoned = null;
        // What the launch asked for failed, so this load is a new one.
        if (failure is not null) returned = null;
        if (requested is { } request) requested = Answers(url, request.Url) ? request with { Began = true } : null;
    }

    /// A navigation took effect at `url`. A new document begins a record of
    /// its own, without the icon of the one it replaced. A move within the
    /// document begins one only when it reaches another page: a fragment is
    /// part of the page it names, and the document keeps its icon. Answers
    /// whether it begins a record.
    ///
    /// A page's scripts can read the identity its media reports carry, so each
    /// document gets one of its own from `ids` that says nothing of the page
    /// or of the document before it: two sites a tab shows can't know each
    /// other by it, and neither can speak for the other.
    public bool Commit(string url, bool sameDocument, IIdSource ids) {
        onScreen = url;
        // A move within the empty document a page opens with shows that document.
        if (!sameDocument || Documents == 0 || requested is { } request && Canonical(request.Url).IsSamePage(Canonical(url)))
            requested = null;
        if (!sameDocument) {
            // Reaching another page renews the crash budget. Finishing a load does
            // not, or a page that stops after every reload would reload forever.
            if (DocumentAddress is { } previous && !new WebAddress(previous).IsSamePage(new WebAddress(url))) crashes = 0;
            failure = null;
            httpFallback = null;
            RecoversWhenShown = false;
            Documents++;
            Media = new($"{ids.Next():N}");
            isLeaving = false;
            if (PublishesSiteControlDocument) {
                siteControlRevision++;
                SiteControlShowsError = false;
                awaitsSiteControlSnapshot = true;
            }
        }
        if (sameDocument && documentUrl is { } shown && new WebAddress(shown).IsSamePage(new WebAddress(url))) return false;
        DocumentAddress = url;
        isRecorded = false;
        RecordsMove = sameDocument;
        record = null;
        if (!sameDocument) Icon = null;
        return true;
    }

    /// A navigation finished at `url`, titled `title`, at `now`. Answers
    /// whether it is the first finish of its document, which the core
    /// records; a later one records nothing.
    public bool Finish(string url, string title, DateTimeOffset now) {
        if (isRecorded) return false;
        DocumentAddress = url;
        isRecorded = true;
        record = (title, now, 0);
        RecordsVisit = returned is not { } address || !Canonical(address).IsSamePage(Canonical(url));
        returned = null;
        return true;
    }

    /// The title the page gave its recorded document since, which its tab
    /// and, while `HistoryTitleWindow` and `HistoryTitleChanges` allow, its
    /// visit take at `now`: the address of the record, the title, and whether
    /// the visit takes it. A visit recorded without a title takes the first
    /// one the page gives whenever it comes, as a page loaded out of sight
    /// names itself only once it is shown. Null while the page shows no title,
    /// the one recorded, or another page than the one recorded.
    public (string Url, string Title, bool Visit)? Retitle(DateTimeOffset now) {
        if (record is not var (recorded, at, visitTitles) || documentUrl is not { } url || string.IsNullOrEmpty(shown.Title)
            || shown.Title == recorded || shown.Url is not { } address || !new WebAddress(address).IsSamePage(new WebAddress(url)))
            return null;
        var visit = recorded.Length == 0 || now - at <= HistoryTitleWindow && visitTitles < HistoryTitleChanges;
        record = (shown.Title, at, visit ? visitTitles + 1 : visitTitles);
        return (url, shown.Title, visit);
    }

    /// A navigation failed as `reason` describes, so the document it was
    /// loading records nothing, and the page shows the failure in place of
    /// where it was heading.
    public void Fail(PageFailure reason) {
        isRecorded = true;
        record = null;
        failure = reason;
        httpFallback = null;
        requested = null;
        shown = shown with { PendingUrl = null };
    }

    /// The page's failure in place of a document from `server` was only that
    /// `server` wants a sign-in first, so the page shows no failure and heads
    /// where it was heading.
    public void ResumeRefusedLoad(Uri server) {
        ArgumentNullException.ThrowIfNull(server);
        if (failure is not { ReplacedDocument: true } refused || !Uri.TryCreate(refused.Url, UriKind.Absolute, out var address)
            || Uri.Compare(address, server, UriComponents.SchemeAndServer, UriFormat.Unescaped, StringComparison.OrdinalIgnoreCase) != 0) return;
        failure = null;
        shown = shown with { PendingUrl = refused.Url };
    }

    /// An error took the document's place, so what the document played ends, and
    /// so do Windows' Site Controls for it.
    internal void NoteErrorDocument(PageFailure reason) {
        if (!reason.ReplacedDocument) return;
        // An engine may show its error page without a commit. A load that fails
        // once its document committed leaves that document playing.
        if (isLeaving) Media?.End();
        if (!PublishesSiteControlDocument) return;
        siteControlRevision++;
        SiteControlShowsError = true;
    }

    /// The page is asked to load `url`, and shows it heading there at once,
    /// unless the page itself asked, as `byPage` says. A load the person asks
    /// for starts crash recovery over.
    public void Load(string url, bool byPage = false) {
        if (StartPageAddress is not null && !IsStartPageAddress(url)) StartPageAddress = null;
        if (failure is not null) returned = null;
        failure = null;
        httpFallback = null;
        crashes = 0;
        RecoversWhenShown = false;
        loadedAt = Interlocked.Increment(ref loads);
        requested = byPage ? null : (url, Began: false, Loaded: false);
        abandoned = null;
        shown = shown with { PendingUrl = url };
    }

    /// The load the page heads to now, of what the person typed as `typed`,
    /// falls back to http when https can't reach it, when `typed` names a
    /// site without a scheme and the page heads to its https address.
    public void FallBackToHttp(AddressResolution typed) {
        ArgumentNullException.ThrowIfNull(typed);
        if (typed.HttpFallback is { } http && Uri.TryCreate(typed.Url, UriKind.Absolute, out var https) && IsHeadingTo(https))
            httpFallback = (https, http);
    }

    /// Whether the page's latest load heads to `address`.
    public bool IsHeadingTo(Uri address) =>
        Uri.TryCreate(shown.PendingUrl, UriKind.Absolute, out var pending) && pending == address;

    /// When the page was last asked to load, later loads ordering after
    /// earlier ones across every page.
    public long LoadedAt => loadedAt;

    /// The http address to load instead of the navigation that failed as
    /// `reported`: the one the page's typed https load falls back to, when
    /// https couldn't reach that address. Taken once; null for any other
    /// failure, which forgets it too.
    public string? TakeHttpFallback(PageFailure reported) {
        ArgumentNullException.ThrowIfNull(reported);
        var fallback = httpFallback;
        httpFallback = null;
        return fallback is var (https, http) && reported.Error.FallsBackToHttp
            && Uri.TryCreate(reported.Url, UriKind.Absolute, out var failed) && failed == https ? http : null;
    }

    /// The load the page was heading to will not happen, so it shows the
    /// document it had.
    public void CancelLoad() {
        requested = null;
        shown = shown with { PendingUrl = null, IsLoading = false };
    }

    /// The person stays on the document when it asks before it goes, so the
    /// page heads nowhere, unless its engine already began the load.
    public void Stay() {
        if (requested is not { Began: false }) return;
        Abandon();
        shown = shown with { PendingUrl = null };
    }

    /// The load the page was asked for ended before its engine began it.
    private void Abandon() {
        abandoned = shown.PendingUrl ?? requested?.Url;
        requested = null;
        keepsDocument = true;
    }

    /// The recorded document the page kept as the load it was asked for ended
    /// before it began, taken once; null when none did.
    public (string Url, string Title)? TakeKeptDocument() {
        if (!keepsDocument) return null;
        keepsDocument = false;
        return isRecorded && record is var (title, _, _) && documentUrl is { } url ? (url, title) : null;
    }

    /// The person left the page's failure for the document behind it.
    public void LeaveFailure() => failure = null;

    /// The page's tab was saved or pinned, which closes as its section keeps
    /// it, so going back from its first entry no longer closes it.
    public void ForgetOpener() => OpenerTabId = null;

    /// The page restores what an earlier page of its tab showed at `url`, and
    /// shows it heading there at once, so its owner does not load it anew.
    public void Restoring(string url) {
        requested = (url, Began: false, Loaded: false);
        abandoned = null;
        shown = shown with { PendingUrl = url };
    }

    /// The page brings back the tab that showed `url` when Crest ended.
    public void Returning(string url) => returned = url;

    /// Another page opened this one for `url`, which it names until it shows
    /// a document. One opened for no address of a site shows an empty document
    /// at once, so it names nothing it heads to later.
    public void Opened(string url) {
        if (new WebAddress(url).Origin is not null) requested = (url, Began: false, Loaded: false);
    }

    /// The page is asked to go to the entry `entryId` names in its history,
    /// and shows its address once the engine heads there.
    public void Request(Guid entryId) {
        if (History.Entry(entryId) is { } entry) requested = (entry.Url, Began: false, Loaded: false);
    }

    /// The page takes on the history its tab's last page held, restoring
    /// that page's engine's history when `restores`.
    public void Resume(PageHistory history, bool restores) {
        History = history;
        history.Reopen(Engine.Kind, restores);
    }

    /// Whether a window shows the page now. A page leaving the screen is
    /// stamped at `now`; one already off screen keeps its stamp. Answers
    /// whether the page came back on screen, which a page ending a video's
    /// Picture in Picture reads.
    public bool Seen(bool isShown, DateTimeOffset now) {
        var returned = isShown && HiddenSince is not null;
        HiddenSince = isShown ? null : HiddenSince ?? now;
        return returned;
    }

    /// The engine reported what the page shows now. A load the page was asked
    /// for that ends before it began leaves the page on its document.
    public void Show(PageSnapshot snapshot) {
        shown = snapshot;
        if (requested is { Began: false } asked) {
            if (snapshot.IsLoading) requested = asked with { Loaded = true };
            else if (asked.Loaded) Abandon();
        }
        if (abandoned is not null && snapshot.PendingUrl == abandoned) {
            shown = snapshot with { PendingUrl = null };
            awaitsSiteControlSnapshot = false;
            return;
        }
        if (snapshot.PendingUrl is null) {
            onScreen = snapshot.Url;
            // A navigation that began and heads nowhere now became a download
            // or was stopped.
            if (requested is { Began: true }) requested = null;
        }
        // The binding delivers snapshots and commits in order.
        awaitsSiteControlSnapshot = false;
    }

    /// The engine reported an icon for the document. Answers whether its tab
    /// may wear it now: the page has a tab and the document is recorded, so
    /// the tab shows it. Otherwise the record adopts it.
    public bool ShowIcon(PageIcon icon) {
        Icon = icon;
        return TabId is not null && isRecorded;
    }

    /// Whether a navigation to `url` is the one to `request` the page was
    /// asked for. An engine spells an address its own way and may reach a site
    /// it knows over https at once, so only the site has to agree. The page
    /// shows `request` either way, never `url`.
    private static bool Answers(string url, string request) {
        var began = new WebAddress(url).Origin;
        var asked = new WebAddress(request).Origin;
        return began == asked
            || asked is not null && asked == new SiteOrigin(WebScheme.Http.Name, asked.Host, WebScheme.Http.DefaultPort)
                && began == new SiteOrigin(WebScheme.Https.Name, asked.Host, WebScheme.Https.DefaultPort);
    }

    /// Whether `url`, which an engine opened a tab for, is the link the person picked from the page's menu, however
    /// the engine spells it.
    internal bool PickedMenuLink(string url) => MenuLink is { } picked && Canonical(picked).IsSamePage(Canonical(url));

    /// Forgets the link the person picked from the page's menu once the page opens `url` for it. The page opens a
    /// picked link once, so a later tab for the same address that names no page is not taken for this one's.
    internal void ForgetMenuLink(string url) {
        if (PickedMenuLink(url)) MenuLink = null;
    }

    /// `url` spelled as its absolute address, so a host spelled without a path names the same page as with one.
    private static WebAddress Canonical(string url) =>
        new(Uri.TryCreate(url, UriKind.Absolute, out var address) ? address.AbsoluteUri : url);

    #endregion

    #region Actions - Crashes

    /// The page's renderer stopped at `now`, for the engine's reason `domain`
    /// and `code`. Answers whether the engine brings the page back now. A page
    /// somebody sees reloads at once while the recovery budget lasts, and past
    /// it shows the failure until the person asks for the page again. A page
    /// nobody sees spends none of the budget and shows no failure, because the
    /// system most often ends a renderer nobody sees to take its memory back:
    /// it comes back once it is seen. So does, at once, a page first reported
    /// stopped after the app came back from the background, where it most
    /// likely stopped.
    public bool Crash(bool isSeen, string domain, long code, DateTimeOffset now) {
        Watch(isSeen, now);
        Documents++;
        Media?.End();
        if (isSeen && !mayHaveStoppedInBackground) return Stopped(domain, code, now);
        CancelLoad();
        RecoversWhenShown = true;
        if (isSeen) Recover(now);
        return isSeen;
    }

    /// Somebody sees the page that stopped while nobody did, and its engine
    /// brings it back at `now`. That spends none of the budget: a page that
    /// stops again in view does, and still ends at the failure.
    public void Recover(DateTimeOffset now) {
        RecoversWhenShown = false;
        mayHaveStoppedInBackground = false;
        aliveInViewSince = now;
    }

    /// Whether somebody sees the page as of `now`. One that stayed alive in
    /// view for `CrashMemory` starts its crash budget over.
    public void Watch(bool isSeen, DateTimeOffset now) {
        if (now - aliveInViewSince >= CrashMemory) {
            crashes = 0;
            mayHaveStoppedInBackground = false;
        }
        aliveInViewSince = isSeen ? aliveInViewSince ?? now : null;
    }

    /// The app came back from the background, where the page's renderer may
    /// have stopped without a report of it yet.
    public void ReturnFromBackground() => mayHaveStoppedInBackground = !RecoversWhenShown;

    /// The renderer of a page somebody sees stopped: it reloads while the
    /// budget lasts, and past it the page shows the failure.
    private bool Stopped(string domain, long code, DateTimeOffset now) {
        crashes++;
        aliveInViewSince = now;
        if (ProcessRecoveryAction.For(crashes).Reloads) return true;
        var reason = new PageFailure(NavigationError.WebContentProcessStopped, ShownAddress, ReplacedDocument: true, domain, code);
        failure = reason;
        NoteErrorDocument(reason);
        CancelLoad();
        return false;
    }

    #endregion
}
