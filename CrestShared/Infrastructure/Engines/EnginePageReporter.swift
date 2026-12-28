import Foundation
import OSLog

/// Tells the core what one page's engine shows and what its navigations and
/// icon do. Every engine binding feeds it the engine's own callbacks, so a
/// page reports the same events whichever engine hosts it:
///
/// - A navigation that loads a new document starts, commits, then finishes
///   with the title it settled on, or fails.
/// - A move within the document, such as `history.pushState` or a fragment,
///   starts and commits when the address changes, and finishes once the
///   page's title settles (see `titleSettleInterval`). A move while a new
///   document is still loading belongs to that load, which finishes it.
/// - An icon is reported when the engine finds one for the document, and
///   again when the page's theme changes the color behind it.
/// - What the page shows, its `PageSnapshot`, is reported at the end of any
///   main-queue turn in which the binding said it changed, and only when it
///   differs from the last one reported, so a burst of engine callbacks costs
///   the core one report. The snapshot carries the address a navigation that
///   has not committed is heading to, which this tracks.
/// - The page's back and forward history is read in the same turn and
///   reported only when it differs from the last one reported.
///
/// The core decides what each event records; this only decides when the
/// engine's callbacks amount to one.
@MainActor
final class EnginePageReporter {
    // MARK: - Static Variables

    /// How long a page's title must hold after a move within its document
    /// before the move finishes. Sites that route in script, such as video,
    /// mail and code hosts, change the address first and set the new page's
    /// title a moment later, sometimes through an interim one such as
    /// "Loading…". Finishing at once would record the previous page's title.
    static let titleSettleInterval: Duration = .milliseconds(500)

    /// The longest a move within the document waits for its title to settle,
    /// counted from the move, so a page whose title never stops changing, such
    /// as one counting unread mail, still records.
    static let titleSettleLimit: Duration = .seconds(2)

    /// The most of a page's title the core is told, in UTF-16 units: the 4,096
    /// characters an imported tab's title may hold, and what Chromium keeps of
    /// a page's own.
    private static let maximumTitleLength = 4_096

    /// The reporters whose page changed in this turn, reported together once
    /// it ends.
    private static var changedThisTurn: [EnginePageReporter] = []

    /// Times reading and reporting a page's history, for Instruments.
    private static let historySignposter = DiagnosticLog.pageHistory.signposter

    // MARK: - Variables

    private let report: @MainActor (any EngineEvent, Data?) -> Void
    /// What the engine shows now, given the address a navigation that has not
    /// committed is heading to.
    private let snapshot: @MainActor (_ pendingURL: String?) -> PageSnapshot
    /// The engine's back and forward history now: its entries, oldest first,
    /// and the index of the one it shows, or nil while it has none to report.
    private let history: @MainActor () -> (entries: [PageHistoryEntry], current: Int)?
    private let pageID: UUID
    /// The last snapshot reported, which a new one must differ from.
    private var reported: PageSnapshot?
    /// The last history reported, which a new one must differ from.
    private var reportedHistory: PageHistoryReported?
    /// The page changed since its last report, which is due when the turn ends.
    private var isReportDue = false
    /// Where a navigation that has not committed is heading.
    private(set) var pendingURL: URL?
    /// The document's address as last reported.
    private var documentURL: URL?
    /// A navigation to a new document started and has not finished or failed.
    private var isLoadingDocument = false
    /// A navigation to a new document started and has not committed, so the
    /// document before it is still on screen.
    private var awaitsCommit = false
    /// The app asked the engine for a load or a step through history whose
    /// navigation has not begun, so the document before it is still on screen,
    /// and the end of an earlier navigation says nothing about where the page
    /// heads.
    private var awaitsStart = false
    /// The person stayed on a document that had already loaded, so the page
    /// loads nothing until it heads somewhere again, whatever WebKit says.
    private var restsAfterStaying = false
    /// Whether the engine is still getting ready to begin what the app asked
    /// for. WebKit loads from the request on, and stops without a navigation
    /// when the request moves within the document, goes nowhere or is stopped.
    private var isStarting: Bool { awaitsStart && snapshot(nil).isLoading }
    /// The move within the document waiting for its title, with the latest
    /// moment it may finish and the timer that finishes it.
    private var settling: (url: URL, deadline: ContinuousClock.Instant, timer: Task<Void, Never>)?
    /// The image the engine found for the document, and where.
    private var icon: (data: Data, url: URL)?
    /// The color the page's theme puts behind its icon.
    private var accent: TabIconAccent?

    // MARK: - Initializers

    /// A reporter for `pageID` that hands each event to `report`, with the
    /// image a `PageIconChanged` names, and reads what the engine shows from
    /// `snapshot`, which is given the pending address to carry, and its
    /// history from `history`.
    init(
        pageID: UUID, snapshot: @escaping @MainActor (_ pendingURL: String?) -> PageSnapshot,
        history: @escaping @MainActor () -> (entries: [PageHistoryEntry], current: Int)?,
        report: @escaping @MainActor (any EngineEvent, Data?) -> Void
    ) {
        self.pageID = pageID
        self.snapshot = {
            var page = snapshot($0)
            page.title = Self.reportedTitle(page.title)
            return page
        }
        self.history = {
            guard var pages = history() else { return nil }
            for index in pages.entries.indices {
                pages.entries[index].title = Self.reportedTitle(pages.entries[index].title)
            }
            return pages
        }
        self.report = report
    }

    /// A reporter that reports through the engine hosting `page`.
    convenience init(
        page: CorePage, snapshot: @escaping @MainActor (_ pendingURL: String?) -> PageSnapshot,
        history: @escaping @MainActor () -> (entries: [PageHistoryEntry], current: Int)?
    ) {
        self.init(pageID: page.id, snapshot: snapshot, history: history) { [weak page] event, icon in
            page?.report(event, icon: icon)
        }
    }

    // MARK: - Actions - State

    /// The address of the document on screen, given the one the engine names.
    /// WebKit names where a navigation is heading as soon as it begins, or as
    /// soon as the app or a swipe asks for it, so until it commits the document
    /// keeps the address last reported for it. `loadsNothingBegun` says the
    /// engine loads while none of its navigations is under way, which is all
    /// the app hears of a swipe through history before it begins.
    func shownURL(engineURL: URL?, loadsNothingBegun: Bool) -> URL? {
        pendingURL == nil && !awaitsStart && !loadsNothingBegun ? engineURL : documentURL ?? engineURL
    }

    /// What the page shows changed. The page reports once this turn ends,
    /// however often this is called before then.
    func stateChanged() {
        guard !isReportDue else { return }
        isReportDue = true
        Self.changedThisTurn.append(self)
        guard Self.changedThisTurn.count == 1 else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated { Self.reportChangedPages() }
        }
    }

    private static func reportChangedPages() {
        let changed = changedThisTurn
        changedThisTurn = []
        for reporter in changed { reporter.reportState() }
    }

    private func reportState() {
        isReportDue = false
        var current = snapshot(pendingURL?.absoluteString)
        if restsAfterStaying { current.isLoading = false }
        if current != reported {
            reported = current
            report(PageStateChanged(pageID: pageID, snapshot: current), nil)
        }
        reportHistory()
    }

    /// Reports the page's history at the end of this turn even when it
    /// matches the last one reported, for a core that asked for an entry the
    /// engine no longer keeps.
    func reportHistoryAgain() {
        reportedHistory = nil
        stateChanged()
    }

    /// Publishes the current history. A binding may call this before the end
    /// of the turn when an input can depend on the new cursor immediately.
    func reportHistory() {
        let interval = Self.historySignposter.beginInterval("Report Page History")
        defer { Self.historySignposter.endInterval("Report Page History", interval) }
        guard let (entries, current) = history() else { return }
        let event = PageHistoryReported(pageID: pageID, entries: entries, current: current)
        guard event != reportedHistory else { return }
        reportedHistory = event
        report(event, nil)
    }

    // MARK: - Actions - Navigation

    /// The page is heading to `url`: the app asked it to load the address, or
    /// the engine accepted a navigation of its document to it.
    func heading(to url: URL?) {
        guard let url else { return }
        restsAfterStaying = false
        pendingURL = url
        stateChanged()
    }

    /// The app asked the engine to load `url`, or to step through history to
    /// it. WebKit names it as the page's from now on, before its navigation
    /// begins.
    func requested(_ url: URL?) {
        awaitsStart = true
        restsAfterStaying = false
        heading(to: url)
    }

    /// A navigation to a new document began, toward `url` when the engine
    /// knows it yet.
    func started(_ url: URL?) {
        cancelSettling()
        isLoadingDocument = true
        restsAfterStaying = false
        awaitsStart = false
        awaitsCommit = true
        if let url { pendingURL = url }
        stateChanged()
        report(NavigationStarted(pageID: pageID, url: url?.absoluteString ?? "", sameDocument: false), nil)
    }

    /// The server sent the navigation that has not committed on to `url`.
    func redirected(to url: URL) {
        pendingURL = url
        stateChanged()
    }

    /// The new document took effect at `url`, without the icon of the one it
    /// replaced.
    func committed(_ url: URL) {
        cancelSettling()
        awaitsCommit = false
        documentURL = url
        pendingURL = nil
        icon = nil
        stateChanged()
        report(NavigationCommitted(pageID: pageID, url: url.absoluteString, sameDocument: false), nil)
    }

    /// The new document finished loading at `url`, titled `title`. Once the
    /// app asked for another, the engine already names that one, so the
    /// document finishes where it last was.
    func finished(_ url: URL, title: String?) {
        let url = isStarting ? documentURL ?? url : url
        cancelSettling()
        isLoadingDocument = false
        awaitsCommit = false
        documentURL = url
        endHeading()
        stateChanged()
        report(NavigationFinished(pageID: pageID, url: url.absoluteString, title: Self.reportedTitle(title ?? "")), nil)
    }

    /// The navigation failed as `failure` describes, and its document records
    /// nothing.
    func failed(_ failure: PageFailure) {
        cancelSettling()
        isLoadingDocument = false
        awaitsCommit = false
        pendingURL = nil
        stateChanged()
        report(NavigationFailed(pageID: pageID, failure: failure), nil)
    }

    /// The navigation stopped without failing, as one that became a download
    /// or was cancelled does, so no new document is loading. One that a load
    /// the app just asked for replaced leaves the page heading to that load.
    func interrupted() {
        isLoadingDocument = false
        awaitsCommit = false
        endHeading()
        stateChanged()
    }

    /// The person chose to stay on a page that asked before leaving, so it
    /// heads nowhere. WebKit goes on naming where it would have headed, and
    /// loading, until another navigation begins.
    func stayed() {
        guard !awaitsCommit else { return }
        awaitsStart = false
        restsAfterStaying = !isLoadingDocument
        pendingURL = nil
        stateChanged()
    }

    /// The page heads nowhere now, unless the app just asked for a load or a
    /// step that has yet to begin.
    private func endHeading() {
        guard !isStarting else { return }
        awaitsStart = false
        pendingURL = nil
    }

    /// The engine's current history entry shows `url`, which ends a navigation
    /// heading there that commits nothing, as a move within the document does.
    /// A new document arrives only once it commits: WebKit moves to its entry
    /// as soon as a step through history is asked for. A move the app asked for
    /// is reported here, because WebKit named its address before it happened.
    func arrived(at url: URL?) {
        guard !awaitsCommit, !isStarting, let url, url == pendingURL else { return }
        pendingURL = nil
        stateChanged()
        if awaitsStart { movedWithinDocument(to: url) }
    }

    /// The page's address changed without a new document: a move within the
    /// one it shows. It finishes once the title settles, unless a new
    /// document is loading, whose own finish covers it. Nothing loads now, so
    /// what the app last asked for has ended too, even when the page never
    /// left its address.
    func movedWithinDocument(to url: URL) {
        if awaitsStart { pendingURL = nil }
        awaitsStart = false
        guard url != documentURL else { return }
        documentURL = url
        stateChanged()
        report(NavigationStarted(pageID: pageID, url: url.absoluteString, sameDocument: true), nil)
        report(NavigationCommitted(pageID: pageID, url: url.absoluteString, sameDocument: true), nil)
        guard !isLoadingDocument else { return }
        cancelSettling()
        let deadline = ContinuousClock.now + Self.titleSettleLimit
        settling = (url, deadline, settle(url, at: min(ContinuousClock.now + Self.titleSettleInterval, deadline)))
    }

    /// The page's title changed, which restarts the wait of a move within the
    /// document, never past its limit.
    func titleChanged() {
        stateChanged()
        guard let pending = settling else { return }
        pending.timer.cancel()
        settling = (
            pending.url, pending.deadline,
            settle(pending.url, at: min(ContinuousClock.now + Self.titleSettleInterval, pending.deadline))
        )
    }

    private func settle(_ url: URL, at instant: ContinuousClock.Instant) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            do { try await Task.sleep(until: instant, clock: .continuous) } catch { return }
            guard let self, self.settling?.url == url else { return }
            self.settling = nil
            self.report(
                NavigationFinished(pageID: self.pageID, url: url.absoluteString, title: self.snapshot(nil).title), nil)
        }
    }

    private func cancelSettling() {
        settling?.timer.cancel()
        settling = nil
    }

    /// `title` as the core is told it: whole, or as many of its first
    /// characters as fit in `maximumTitleLength`, none of them split.
    private static func reportedTitle(_ title: String) -> String {
        guard title.utf16.count > maximumTitleLength else { return title }
        let limit = title.utf16.index(title.startIndex, offsetBy: maximumTitleLength)
        var end = title.startIndex
        while true {
            let next = title.index(after: end)
            guard next <= limit else { return String(title[..<end]) }
            end = next
        }
    }

    // MARK: - Actions - Icon

    /// The engine found `data` as the icon of the document at `url`.
    func foundIcon(_ data: Data?, at url: URL?) {
        guard let data, !data.isEmpty, let url else { return }
        icon = (data, url)
        reportIcon()
    }

    /// The page's theme puts `accent` behind its icon.
    func themeChanged(_ accent: TabIconAccent?) {
        guard accent != self.accent else { return }
        self.accent = accent
        reportIcon()
    }

    private func reportIcon() {
        guard let icon else { return }
        report(PageIconChanged(pageID: pageID, url: icon.url.absoluteString, accent: accent), icon.data)
    }
}
