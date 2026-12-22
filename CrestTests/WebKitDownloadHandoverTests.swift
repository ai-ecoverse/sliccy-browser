import WebKit
import XCTest

@testable import Crest

/// WebKit ends a navigation that becomes a download and hands the download
/// over in either order, and sometimes loses the download between the two.
/// The page's delegate hears both here as WebKit sends them, and the wait
/// between them passes only when the test moves its clock.
@MainActor
final class WebKitDownloadHandoverTests: XCTestCase {
    private let clock = ManualClock()
    private var server: BrowserPrivacyHTTPServer!
    private var browser: BrowserStore!
    private var page: BrowserPage!
    private var space: SpaceState.Seed!

    private var downloads: [DownloadState] { browser.core.state.downloads }

    override func setUp() async throws {
        server = try BrowserPrivacyHTTPServer()
        server.overrideResponse = { _ in
            ("200 OK", "Content-Type: application/zip\r\nContent-Disposition: attachment\r\n", Data("file".utf8))
        }
        try await server.start()
        space = try XCTUnwrap(SessionState.Seed.preview.spaces.first)
        browser = BrowserStore.hostingPages(SessionState.Seed(spaces: [space]), core: .hostingPages(clock: clock))
        page = try XCTUnwrap(
            browser.openWebKitPage(in: space.id, for: nil).map { opened in
                BrowserPage(
                    corePage: opened.core, webKitPage: opened.webKit, dialogPresenter: BrowserDialogPresenter(),
                    downloadCenter: BrowserDownloadCenter(core: browser.core),
                    permissionCenter: BrowserSitePermissionCenter(core: browser.core), spaceID: space.id,
                    profileID: space.profileID, spaceName: space.settings.name)
            })
    }

    override func tearDown() async throws {
        server.stop()
        page = nil
        browser = nil
    }

    // MARK: - Tests

    func testADownloadWebKitLosesIsListedAsNeverStartedAndContinuesItsRowWhenItComesLate() async throws {
        let response = answerWithDownload()
        interrupt()
        try await passSteps(4)
        XCTAssertTrue(downloads.isEmpty)
        try await passSteps(1)
        try await waitUntil("the lost download to be listed") { !downloads.isEmpty }
        let lost = try XCTUnwrap(downloads.first)
        XCTAssertEqual(lost.phase, .failed)
        XCTAssertEqual(lost.failure, .notStarted)
        XCTAssertEqual(lost.profileID, space.profileID)

        await handOver(response)
        try await waitUntil("the row to become the download") { downloads.first?.phase == .preparing }
        XCTAssertEqual(downloads.map(\.id), [lost.id])
        XCTAssertNil(downloads.first?.failure)
    }

    func testADownloadHandedOverAfterItsNavigationEndsIsListedOnce() async throws {
        let response = answerWithDownload()
        interrupt()
        // The download comes as late as it can without being lost.
        try await passSteps(4)
        await handOver(response)
        try await waitUntil("the wait to end") { !clock.hasSleeper }
        try await waitUntil("the download to be listed") { !downloads.isEmpty }
        XCTAssertEqual(downloads.map(\.phase), [.preparing])
    }

    func testADownloadHandedOverBeforeItsNavigationEndsIsListedOnceAndStartsNoWait() async throws {
        let response = answerWithDownload()
        await handOver(response)
        interrupt()
        try await waitUntil("the download to be listed") { !downloads.isEmpty }
        XCTAssertFalse(clock.hasSleeper)
        XCTAssertEqual(downloads.map(\.phase), [.preparing])
    }

    /// Closing a tab stops no download, so one lost meanwhile is still listed.
    func testClosingTheTabDuringTheWaitStillListsTheLostDownload() async throws {
        _ = answerWithDownload()
        interrupt()
        page.release(keepingState: false)
        page = nil
        try await passSteps(5)
        try await waitUntil("the lost download to be listed") { !downloads.isEmpty }
        XCTAssertEqual(downloads.map(\.failure), [.notStarted])
        XCTAssertEqual(downloads.map(\.profileID), [space.profileID])
    }

    // MARK: - Actions - WebKit's callbacks

    private var fileURL: URL { server.url(host: "127.0.0.1", path: "/file.zip") }

    /// WebKit asks about a response that is a file.
    private func answerWithDownload() -> WKNavigationResponse {
        let response = FileResponse.make(for: fileURL)
        var answer: WKNavigationResponsePolicy?
        page.webView(page.webView, decidePolicyFor: response) { answer = $0 }
        XCTAssertEqual(answer, .download)
        return response
    }

    /// WebKit ends the navigation, as it does for every download.
    private func interrupt() {
        page.webView(
            page.webView, didFailProvisionalNavigation: nil, withError: NSError(domain: "WebKitErrorDomain", code: 102))
    }

    /// WebKit hands over the download `response` became.
    private func handOver(_ response: WKNavigationResponse) async {
        let download = await page.webView.startDownload(using: URLRequest(url: fileURL))
        page.webView(page.webView, navigationResponse: response, didBecome: download)
    }

    /// Lets `count` seconds of the wait pass, each once the wait has got to it.
    private func passSteps(_ count: Int) async throws {
        for _ in 0..<count {
            try await waitUntil("the wait to go on") { clock.hasSleeper }
            clock.advance(by: .seconds(1))
        }
    }
}

/// A main-frame response WebKit can only download.
private final class FileResponse: WKNavigationResponse {
    private var file = URLResponse()

    override var isForMainFrame: Bool { true }
    override var canShowMIMEType: Bool { false }
    override var response: URLResponse { file }

    /// WebKit's own part of the object is never set up here, so it must not be
    /// torn down either: each response outlives its test.
    static func make(for url: URL) -> FileResponse {
        let response = FileResponse()
        response.file = URLResponse(
            url: url, mimeType: "application/zip", expectedContentLength: 4, textEncodingName: nil)
        _ = Unmanaged.passRetained(response)
        return response
    }
}

/// A clock whose time moves only when a test moves it.
private final class ManualClock: Clock, @unchecked Sendable {
    // MARK: - Types

    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    // MARK: - Variables

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: (deadline: Instant, continuation: CheckedContinuation<Void, any Error>)] = [:]

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }
    var hasSleeper: Bool { lock.withLock { !sleepers.isEmpty } }

    // MARK: - Actions - Time

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isDue = lock.withLock {
                    guard deadline > current, !Task.isCancelled else { return true }
                    sleepers[id] = (deadline, continuation)
                    return false
                }
                if isDue { continuation.resume() }
            }
        } onCancel: {
            lock.withLock { sleepers.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves time on by `duration` and wakes every wait that ends by then.
    func advance(by duration: Duration) {
        let woken = lock.withLock {
            current = current.advanced(by: duration)
            let due = sleepers.filter { $0.value.deadline <= current }
            for id in due.keys { sleepers[id] = nil }
            return due.values.map(\.continuation)
        }
        for continuation in woken { continuation.resume() }
    }
}
