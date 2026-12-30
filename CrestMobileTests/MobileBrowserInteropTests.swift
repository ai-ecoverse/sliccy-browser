import Foundation
import Network
import UIKit
import WebKit
import XCTest

@testable import CrestMobile

@MainActor
final class MobileBrowserInteropTests: XCTestCase {

    func testPrivateDisguisedExecutableDownloadWaitsForItsSpaceAndCancellationWritesNothing() async throws {
        let filename = "crest-private-\(UUID().uuidString).jpg"
        let server = try MobileDownloadHTTPServer(
            payload: Data("potentially dangerous private download".utf8),
            filename: filename,
            mimeType: "application/x-mach-binary"
        )
        let port = try await server.start()
        let sourceURL = try XCTUnwrap(URL(string: "http://localhost:\(port)/\(filename)"))
        let destination = URL.documentsDirectory
            .appendingPathComponent("Downloads", isDirectory: true)
            .appendingPathComponent(filename)
        let browser = BrowserStore.privateBrowsing(core: .hostingPages())
        let permissionCenter = BrowserSitePermissionCenter(core: browser.core)
        let pages = MobileBrowserPageStore(
            browser: browser,
            workspaceKind: .private,
            permissionCenter: permissionCenter
        )
        let privateSpace = try XCTUnwrap(browser.shownSpace)
        let sourceOrigin = try XCTUnwrap(SiteOrigin(url: sourceURL))
        permissionCenter.setDecision(
            .grantForSession,
            for: .automaticDownloads,
            origin: sourceOrigin,
            in: privateSpace.id
        )
        try browser.showFirstTab()
        pages.select()
        let page = try XCTUnwrap(pages.activePage)
        defer {
            server.stop()
            try? FileManager.default.removeItem(at: destination)
            pages.closePrivateBrowsingSession(browser.spaceModels.map(BrowserSpaceRuntimeAssignment.init(space:)))
        }

        // User initiation bypasses the extra prompt for ordinary installers.
        // An executable disguised as an image still requires confirmation.
        page.webView.startDownload(using: URLRequest(url: sourceURL)) { download in
            page.webKitPage.startDownload(download, isUserInitiated: true)
        }

        // The core lists the question a moment before the app's own copy of the
        // download follows.
        try await waitUntil(timeout: .seconds(5)) {
            pages.downloadCenter.items.first?.phase == .awaitingApproval
        }
        let question = try XCTUnwrap(browser.core.query(WaitingQuestions()).questions.first)
        XCTAssertEqual(question.windowID, browser.windowID)
        guard case .buttonPrompt(let prompt) = question.surface else { return XCTFail("The download must ask.") }
        XCTAssertTrue(prompt.display.title.contains(filename))
        XCTAssertTrue(prompt.display.paragraphs.contains { $0.contains("localhost") && $0.contains("Private") })
        XCTAssertEqual(
            pages.downloadCenter.items.first?.profileID,
            privateSpace.profileID
        )

        _ = try browser.core.send(AnswerDownloadApproval(promptID: question.promptID, approved: false))

        try await waitUntil(timeout: .seconds(5)) {
            pages.downloadCenter.items.contains {
                if case .canceled = $0.phase { return true }
                return false
            }
        }
        XCTAssertEqual(pages.downloadCenter.items.first?.phase, .canceled)
        XCTAssertEqual(
            pages.downloadCenter.items.first?.message,
            "Canceled before downloading a potentially dangerous file."
        )
        XCTAssertNil(pages.downloadCenter.items.first?.destinationURL)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testADownloadFromAnotherSiteFollowsThePagesAutomaticDownloadChoice() async throws {
        let filename = "crest-cdn-\(UUID().uuidString).payload"
        // An HTML attachment downloads like any other file. For most other
        // types WebKit asks Quick Look what the file is, which takes seconds
        // in the Simulator, before the navigation becomes a download.
        let fileServer = try MobileDownloadHTTPServer(
            payload: Data("download served by another site".utf8),
            filename: filename,
            mimeType: "text/html"
        )
        let pageServer = try MobileDownloadHTTPServer(
            payload: Data(),
            filename: "",
            pageHTML: "<!doctype html><title>Release</title>"
        )
        defer {
            pageServer.stop()
            fileServer.stop()
        }
        let pagePort = try await pageServer.start()
        let filePort = try await fileServer.start()
        let pageURL = try XCTUnwrap(URL(string: "http://localhost:\(pagePort)/page"))
        // The file comes from another site, as a release page's files come
        // from its CDN. Only the port differs, which is another site to Crest
        // but not to WebKit: a navigation that changes process can lose its
        // download.
        let fileURL = try XCTUnwrap(URL(string: "http://localhost:\(filePort)/\(filename)"))
        let profileID = UUID()
        let tab = TabState.Seed(title: "Release", url: nil, placement: .current)
        let space = SpaceState.Seed(
            profileID: profileID,
            name: "Download Space",
            symbol: "arrow.down.circle",
            accent: .teal,
            folders: [],
            tabs: [tab]
        )
        let browser = BrowserStore.hostingPages(SessionState.Seed(spaces: [space]))
        let permissionCenter = BrowserSitePermissionCenter(core: browser.core)
        let downloads = MobileBrowserDownloads(core: browser.core, permissionCenter: permissionCenter)
        let page = try XCTUnwrap(
            browser.openWebKitPage(in: space.id, for: tab.id).map { opened in
                MobileBrowserPage(
                    corePage: opened.core,
                    webKitPage: opened.webKit,
                    tab: browser.pageTab(tab.id, in: space.id),
                    space: browser.hostedSpace(space.id),
                    downloadCenter: downloads.center,
                    permissionCenter: permissionCenter
                )
            }
        )
        permissionCenter.setDecision(
            .denyPersistently,
            for: .automaticDownloads,
            origin: try XCTUnwrap(SiteOrigin(url: pageURL)),
            in: space.id
        )
        // Only this test's page goes without Safe Browsing; the app keeps it
        // on. WebKit holds a download until Safe Browsing has answered for its
        // address, which can take minutes on a newly created simulator.
        page.webView.configuration.preferences.isFraudulentWebsiteWarningEnabled = false

        page.webView.load(URLRequest(url: pageURL))
        try await waitUntil(timeout: .seconds(15)) {
            page.webView.backForwardList.currentItem?.url == pageURL && !page.webView.isLoading
        }
        // While this navigation becomes a download, the web view's URL is
        // already the file's; the page's site still owns the choice.
        // In the Simulator WebKit at times ends the navigation and never hands
        // the download over, in a plain web view too, so the test asks again.
        let center = downloads.center
        let clock = ContinuousClock()
        var nextLoad = clock.now
        try await waitUntil(timeout: .seconds(45)) {
            if center.items.isEmpty, clock.now >= nextLoad {
                page.webView.load(URLRequest(url: fileURL))
                nextLoad = clock.now.advanced(by: .seconds(10))
            }
            return center.items.contains { $0.phase != .preparing }
        }
        XCTAssertEqual(center.items.first?.phase, .blockedAutomaticDownload)
        await Self.removeDataStore(profileID)
    }

    private static func removeDataStore(_ identifier: UUID) async {
        await withCheckedContinuation { continuation in
            WKWebsiteDataStore.remove(forIdentifier: identifier) { _ in continuation.resume() }
        }
    }
}

private enum MobileBrowserInteropTestError: Error {
    case listenerFailed
}

private final class MobileDownloadHTTPServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.pauldavis.crest.tests.mobile-download")
    private let responseData: Data
    private let unauthorizedResponseData: Data
    private let requiredAuthorizationHeader: String?
    /// The page `GET /page` answers with, when the server has one.
    private let pageResponseData: Data?

    init(
        payload: Data,
        filename: String,
        mimeType: String = "application/octet-stream",
        basicAuthentication: (username: String, password: String)? = nil,
        pageHTML: String? = nil
    ) throws {
        listener = try NWListener(using: .tcp, on: .any)
        pageResponseData = pageHTML.map { html in
            Data(
                """
                HTTP/1.1 200 OK\r
                Content-Type: text/html\r
                Content-Length: \(html.utf8.count)\r
                Connection: close\r
                \r
                \(html)
                """.utf8
            )
        }
        let header = """
            HTTP/1.1 200 OK\r
            Content-Type: \(mimeType)\r
            Content-Disposition: attachment; filename="\(filename)"\r
            Content-Length: \(payload.count)\r
            Connection: close\r
            \r

            """
        responseData = Data(header.utf8) + payload
        unauthorizedResponseData = Data(
            """
            HTTP/1.1 401 Unauthorized\r
            WWW-Authenticate: Basic realm="Crest Tests"\r
            Content-Length: 0\r
            Connection: close\r
            \r

            """.utf8
        )
        requiredAuthorizationHeader = basicAuthentication.map {
            let encoded = Data("\($0.username):\($0.password)".utf8).base64EncodedString()
            return "authorization: basic \(encoded)".lowercased()
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.serve(connection)
        }
    }

    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard let port = listener.port else {
                        listener.stateUpdateHandler = nil
                        continuation.resume(throwing: MobileBrowserInteropTestError.listenerFailed)
                        return
                    }
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: port.rawValue)
                case .failed:
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: MobileBrowserInteropTestError.listenerFailed)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop() {
        listener.cancel()
    }

    private func serve(_ connection: NWConnection) {
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard state == .ready, let self, let connection else { return }
            connection.receive(minimumIncompleteLength: 1, maximumLength: 32_768) {
                [weak self, weak connection] data, _, _, error in
                guard let self, let connection, data != nil, error == nil else {
                    connection?.cancel()
                    return
                }
                let request = data.flatMap { String(data: $0, encoding: .utf8) }?.lowercased()
                let response =
                    if let pageResponseData, request?.hasPrefix("get /page ") == true {
                        pageResponseData
                    } else {
                        requiredAuthorizationHeader.map {
                            request?.contains($0) == true ? responseData : unauthorizedResponseData
                        } ?? responseData
                    }
                connection.send(
                    content: response,
                    contentContext: .defaultMessage,
                    isComplete: true,
                    completion: .contentProcessed { _ in connection.cancel() }
                )
            }
        }
        connection.start(queue: queue)
    }
}
