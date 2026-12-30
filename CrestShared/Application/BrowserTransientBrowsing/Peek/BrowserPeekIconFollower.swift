import Foundation

/// Finds the icon of the site a Peek shows, for the tab the Peek opened from
/// to show over its own.
///
/// A Peek of the tab's own site starts with the tab's icon. Any other shows
/// what its page's engine finds, never the image the engine shows until then,
/// and nothing once the page has finished loading without one for a while.
@MainActor
final class BrowserPeekIconFollower {
    // MARK: - Types

    /// What the wait for an icon starts over with: the site the page shows,
    /// and whether it is still loading.
    struct Moment: Equatable {
        let host: String?
        let isLoading: Bool
    }

    // MARK: - Static Variables

    /// How long a loaded page may still find its icon.
    private static let wait = Duration.milliseconds(DesignTabPeekPose.iconWaitMilliseconds)

    // MARK: - Variables

    private let request: BrowserPeekRequest
    private let browser: BrowserStore
    private let coordinator: BrowserTransientBrowsingCoordinator
    /// The Peek's page, while it has one. Reading it observes its owner.
    private let page: @MainActor () -> CorePage?
    /// The site whose icon the tab shows.
    private var shownHost: String?

    /// What the page shows now.
    var moment: Moment {
        let live = page()?.live
        return Moment(host: live?.documentURL?.host() ?? request.url.host(), isLoading: live?.isLoading ?? true)
    }

    // MARK: - Initializers

    init(
        request: BrowserPeekRequest, browser: BrowserStore, coordinator: BrowserTransientBrowsingCoordinator,
        page: @escaping @MainActor () -> CorePage?
    ) {
        self.request = request
        self.browser = browser
        self.coordinator = coordinator
        self.page = page
        browser.core.follow(TransientPageIconFound.self, owner: self) { [weak self] in self?.found($0) }
    }

    // MARK: - Actions - Following

    /// Follows the page into `moment`: a site it already knows the icon of
    /// shows at once, and one that has loaded without an icon is given a
    /// while longer to find it.
    func follow(_ moment: Moment) async {
        showKnownIcon(of: moment.host)
        guard shownHost != moment.host, !moment.isLoading else { return }
        do { try await Task.sleep(for: Self.wait) } catch { return }
        guard shownHost != moment.host else { return }
        coordinator.showIcon(nil, for: request)
    }

    /// The engine found an icon for a page.
    private func found(_ icon: TransientPageIconFound) {
        guard let page = page(), page.id == icon.pageID, let data = browser.core.engines.icon(of: page.id) else {
            return
        }
        show(FaviconAssets.Image(data), of: moment.host)
    }

    /// Shows the tab's own icon while the Peek shows the tab's own site.
    private func showKnownIcon(of host: String?) {
        guard let host, shownHost != host,
            let source = browser.spaceModel(matching: request.assignment)?.tabs.model(request.sourceTabID),
            source.address?.host() == host, let known = browser.core.state.favicons.icon(of: request.sourceTabID)
        else { return }
        show(known, of: host)
    }

    private func show(_ icon: FaviconAssets.Image, of host: String?) {
        guard !icon.identity.isEngineStandIn else { return }
        shownHost = host
        coordinator.showIcon(icon, for: request)
    }
}
