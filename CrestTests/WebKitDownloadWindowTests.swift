import WebKit
import XCTest

@testable import Crest

/// The empty window a Quick Window's page opens and then points at a file, as
/// some sites' download buttons do.
@MainActor
final class WebKitDownloadWindowTests: XCTestCase {
    /// The file downloads whole, asked for once, though its window goes as it
    /// starts, and under the Quick Window's site choices. The Quick Window's
    /// page stays as it was, and it has one such window at a time.
    func testAFileDownloadsFromAnEmptyWindowAQuickWindowOpens() async throws {
        let server = try BrowserPrivacyHTTPServer()
        try await server.start()
        defer { server.stop() }
        server.overrideResponse = { request in
            request.path == "/file"
                ? (
                    "200 OK",
                    "Content-Type: application/octet-stream\r\nContent-Disposition: attachment; filename=\"a.bin\"\r\n",
                    Data("file".utf8)
                )
                : ("200 OK", "Content-Type: text/html\r\n", Data("<!doctype html><p>Page</p>".utf8))
        }
        let (store, page, lease) = try quickWindow()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let prompts = BrowserDownloadPrompts(
            core: store.core, approve: { _, _ in true },
            resolveDestination: { name, _, _ in
                .destination(folder.appending(path: name), securityScopedURL: nil)
            })
        defer { withExtendedLifetime((lease, prompts)) {} }
        let start = server.url(host: "127.0.0.1", path: "/start")
        page.load(start)
        try await waitUntil("the Quick Window to load") { page.live.documentURL == start && !page.live.isLoading }
        let tabs = store.shownSpace?.tabs.models.map(\.id)

        // The second window takes the first one's place, and its file downloads.
        let file = server.url(host: "127.0.0.1", path: "/file").absoluteString
        try await run(
            """
            const first = window.open(''), second = window.open('');
            first.location.href = '\(file)?first';
            second.location.href = '\(file)?second';
            """, in: page)
        try await waitUntil("the file to download") { store.core.state.downloads.first?.phase == .finished }
        XCTAssertEqual(try Data(contentsOf: folder.appending(path: "a.bin")), Data("file".utf8))
        XCTAssertEqual(server.requests.filter { $0.path == "/file" }.map(\.query), ["second"])
        XCTAssertEqual(page.live.documentURL, start)
        XCTAssertEqual(store.shownSpace?.tabs.models.map(\.id), tabs)

        // A site the person blocked from downloading by itself is still blocked.
        try store.core.send(
            DecideSitePermission(
                spaceID: try XCTUnwrap(store.shownSpace?.id), origin: try XCTUnwrap(SiteOrigin(url: start)),
                permission: .automaticDownloads, detail: nil, decision: .denyPersistently))
        // WebKit counts what a script does within a second of a click as the
        // person's own, so the file waits longer than that.
        try await run(
            "const blocked = window.open(''); setTimeout(() => blocked.location.href = '\(file)?blocked', 1500);",
            in: page)
        try await waitUntil("the site's choice to stop the file") {
            store.core.state.downloads.contains { $0.phase == .blockedAutomaticDownload }
        }
        XCTAssertEqual(store.core.state.downloads.count, 2)

        // A page such a window would show loads in the Quick Window, but not
        // one that answers a form, which would be asked for without it.
        try await run(
            """
            globalThis.form = window.open('');
            form.document.write('<form method="post" action="\(start.absoluteString)?sent"></form>');
            form.document.forms[0].submit();
            """, in: page)
        try await waitUntil("the form's window to close") {
            try await page.webView.callAsyncJavaScript("return form.closed", contentWorld: .page) as? Bool == true
        }
        try await run("window.open('').location.href = '\(start.absoluteString)?shown';", in: page)
        try await waitUntil("the page to load in the Quick Window") {
            page.live.documentURL?.query() == "shown" && !page.live.isLoading
        }
        XCTAssertEqual(server.requests.filter { $0.query == "sent" }.count, 1)
        XCTAssertEqual(server.requests.last { $0.query == "shown" }?.headers["referer"], start.absoluteString)
        XCTAssertEqual(store.shownSpace?.tabs.models.map(\.id), tabs)
    }

    /// A window nothing loads in ends by itself.
    func testAnEmptyWindowEndsAtItsTimeLimit() async throws {
        let (_, page, lease) = try quickWindow()
        defer { withExtendedLifetime(lease) {} }
        let configuration = try XCTUnwrap(page.webView.configuration.copy() as? WKWebViewConfiguration)
        var ended = 0
        let window = WebKitDownloadWindow(
            WebKitPopup(configuration: configuration), from: try XCTUnwrap(page.webKitEnginePage),
            lifetime: .milliseconds(50), showsPage: { _ in XCTFail("An empty window shows no page.") },
            ended: { _ in ended += 1 })
        try await waitUntil("the window to end") { ended == 1 }
        window.end()
        XCTAssertEqual(ended, 1)
    }

    // MARK: - Support

    private func quickWindow() throws -> (BrowserStore, BrowserPage, BrowserTransientPageLease) {
        let store = BrowserStore.hostingPages(.subSpaces)
        let pages = BrowserPagePool(browser: store, usesEphemeralWebsiteDataStores: true)
        let lease = try XCTUnwrap(
            pages.makeTransientPageLease(
                url: try XCTUnwrap(URL(string: "about:blank")), in: try XCTUnwrap(store.shownSpace)))
        return (store, try XCTUnwrap(lease.page), lease)
    }

    private func run(_ script: String, in page: BrowserPage) async throws {
        _ = try await page.webView.callAsyncJavaScript(script, contentWorld: .page)
    }
}
