import Foundation
import WebKit

/// One page response Crest answered with a download, from that answer until
/// WebKit hands the download over. WebKit can lose the download as it moves
/// the navigation to a new page process, and never says so: the navigation is
/// interrupted, as every navigation that becomes a download is, and nothing
/// follows. The two callbacks come in either order, milliseconds apart, so an
/// interrupted response waits a few seconds before its download counts as lost.
@MainActor
final class WebKitDownloadHandover {
    // MARK: - Static Variables

    /// How long an interrupted response waits for its download, as this many
    /// steps. A main thread that was held up, or an app that was suspended,
    /// uses up one step at most, so WebKit's callbacks still get their turn
    /// before the wait ends.
    private static let waitSteps = 5
    private static let waitStep: Duration = .seconds(1)

    // MARK: - Variables

    /// The engine's name for the download, which a download handed over late
    /// takes too, so it takes over the record of the one that was lost.
    let id = UUID()
    let profileID: UUID
    let pageID: UUID
    /// The page WebKit hands the download to; once it's gone, WebKit can't.
    private weak var page: WebKitEnginePage?
    /// The response WebKit names again when it hands the download over.
    let response: WKNavigationResponse
    private let navigation: WKNavigation?
    let startedAt = Date.now
    private var wait: Task<Void, Never>?
    /// Whether the wait an interruption began still goes on.
    private(set) var isWaiting = false

    /// The name the file goes by until WebKit asks where it goes.
    var filename: String { response.response.suggestedFilename?.nilIfEmpty ?? "download" }

    /// Whether WebKit can still hand the download over, or the wait to call
    /// it lost still goes on.
    var isPending: Bool { page != nil || isWaiting }

    // MARK: - Initializers

    init(of response: WKNavigationResponse, navigation: WKNavigation?, on page: WebKitEnginePage) {
        profileID = page.profileID
        pageID = page.id
        self.page = page
        self.response = response
        self.navigation = navigation
    }

    // MARK: - Actions - Waiting

    /// Whether `navigation`, which ended on page `pageID`, is the one this
    /// response belongs to, which had not ended before.
    func belongs(to navigation: WKNavigation?, on pageID: UUID) -> Bool {
        self.pageID == pageID && self.navigation === navigation && wait == nil
    }

    /// Waits for WebKit to hand the download over, on `clock`, and runs `lost`
    /// if it hasn't by the end.
    func waitForDownload(on clock: any Clock<Duration>, lost: @escaping @MainActor () -> Void) {
        guard wait == nil else { return }
        isWaiting = true
        wait = Task {
            for _ in 0..<Self.waitSteps {
                try? await clock.sleep(for: Self.waitStep)
                guard !Task.isCancelled else { return }
            }
            isWaiting = false
            lost()
        }
    }

    /// WebKit handed the download over, so nothing waits for it.
    func end() {
        wait?.cancel()
        isWaiting = false
    }
}
