import Foundation
import Synchronization
import WebKit

@MainActor
enum BrowserVisitedLinkStyler {
    // MARK: - Types

    #if os(macOS)
        private final class AppliedState {
            weak var store: NSObject?
            var pageURL: URL
            var visited: Set<String>

            init(store: NSObject, pageURL: URL, visited: Set<String>) {
                self.store = store
                self.pageURL = pageURL
                self.visited = visited
            }
        }
    #endif

    // MARK: - Static Variables

    nonisolated private static let maximumVisitedURLCount = 5_000
    nonisolated private static let maximumNormalizedCacheCount = 8_192
    nonisolated private static let normalizedCache = Mutex<[String: String?]>([:])
    private static let contentWorld = WKContentWorld.world(
        name: "com.pauldavis.crest.visited-links"
    )
    #if os(macOS)
        private static let appliedStates = NSMapTable<WKWebView, AppliedState>.weakToStrongObjects()
    #endif

    nonisolated static func supports(_ pageURL: URL) -> Bool {
        pageURL.webScheme != nil && pageURL.host() != nil
    }

    nonisolated static func normalizedVisitedURLStrings(
        _ history: [HistoryEntryState]
    ) -> [String] {
        let addresses = history.prefix(maximumVisitedURLCount).map(\.url)
        guard !addresses.isEmpty else { return [] }
        let unseen: [String] = normalizedCache.withLock { cache in
            var missing: [String] = []
            var seenMissing: Set<String> = []
            for address in addresses where cache.index(forKey: address) == nil {
                if seenMissing.insert(address).inserted {
                    missing.append(address)
                }
            }
            return missing
        }
        if !unseen.isEmpty {
            let resolved = (try? CrestCore.answer(HistoryAddresses(addresses: unseen)))?.normalized ?? []
            if resolved.count == unseen.count {
                normalizedCache.withLock { cache in
                    if cache.count + unseen.count > maximumNormalizedCacheCount {
                        cache.removeAll(keepingCapacity: true)
                    }
                    for (raw, normalized) in zip(unseen, resolved) {
                        cache[raw] = normalized
                    }
                }
            } else {
                // Fallback if the core answer was unavailable.
                return resolved.compactMap { $0 }
            }
        }
        return normalizedCache.withLock { cache in
            addresses.compactMap { cache[$0] ?? nil }
        }
    }

    static func apply(
        history: [HistoryEntryState],
        to webView: WKWebView
    ) async {
        guard let pageURL = webView.url, supports(pageURL) else { return }
        #if os(macOS)
            guard let store = BrowserNativeVisitedLinkStore(webView: webView) else {
                return
            }
            let visitedURLStrings = normalizedVisitedURLStrings(history)
            let currentSet = Set(visitedURLStrings)
            let previous = appliedStates.object(forKey: webView)
            let canApplyIncrementally =
                previous != nil
                && previous?.store === store.rawObject
                && currentSet.isSuperset(of: previous?.visited ?? [])
            if canApplyIncrementally, let previous {
                let addedStrings = visitedURLStrings.filter { !previous.visited.contains($0) }
                if !addedStrings.isEmpty {
                    store.add(addedStrings.compactMap(URL.init(string:)))
                }
                let variantCandidates: [String]
                if previous.pageURL == pageURL {
                    variantCandidates = addedStrings
                } else {
                    variantCandidates = visitedURLStrings
                }
                if !variantCandidates.isEmpty {
                    let pageURLVariants = await matchingPageURLVariants(
                        visitedURLStrings: variantCandidates,
                        in: webView
                    )
                    store.add(pageURLVariants)
                }
                previous.pageURL = pageURL
                previous.visited = currentSet
            } else {
                store.replace(with: visitedURLStrings.compactMap(URL.init(string:)))
                let pageURLVariants = await matchingPageURLVariants(
                    visitedURLStrings: visitedURLStrings,
                    in: webView
                )
                store.add(pageURLVariants)
                appliedStates.setObject(
                    AppliedState(store: store.rawObject, pageURL: pageURL, visited: currentSet),
                    forKey: webView
                )
            }
        #endif
    }

    #if os(macOS)
        // A test hook: Debug builds, and CI's Release test build, which alone passes CREST_TEST_FIXTURES.
        #if DEBUG || CREST_TEST_FIXTURES
            static func containsVisitedURL(_ url: URL, in webView: WKWebView) -> Bool {
                BrowserNativeVisitedLinkStore(webView: webView)?.contains(url) == true
            }
        #endif

        private static func matchingPageURLVariants(
            visitedURLStrings: [String],
            in webView: WKWebView
        ) async -> [URL] {
            guard
                let result = try? await webView.callAsyncJavaScript(
                    pageURLVariantScript,
                    arguments: ["visitedURLs": visitedURLStrings],
                    in: nil,
                    contentWorld: contentWorld
                ) as? [String]
            else { return [] }
            return result.compactMap(URL.init(string:))
        }

        private static let pageURLVariantScript = BrowserPageScript("visited-links").source
    #endif
}

#if os(macOS)
    /// Runtime access to WebKit's native visited-link store.
    ///
    /// WKWebView does not publish this browser-facing facility. Crest's directly
    /// distributed macOS app already resolves WebKit browser SPI defensively;
    /// keeping it out of the iOS build preserves App Store compatibility there.
    @MainActor
    private struct BrowserNativeVisitedLinkStore {
        private typealias ContainsVisitedLink =
            @convention(c) (
                AnyObject,
                Selector,
                NSURL
            ) -> Bool

        private static let storeSelector = NSSelectorFromString("_visitedLinkStore")
        private static let addSelector = NSSelectorFromString("addVisitedLinkWithURL:")
        private static let containsSelector = NSSelectorFromString("containsVisitedLinkWithURL:")
        private static let removeAllSelector = NSSelectorFromString("removeAll")

        private let store: NSObject

        var rawObject: NSObject { store }

        init?(webView: WKWebView) {
            let configuration = webView.configuration
            guard configuration.responds(to: Self.storeSelector),
                let store = configuration.perform(Self.storeSelector)?.takeUnretainedValue()
                    as? NSObject,
                store.responds(to: Self.addSelector),
                store.responds(to: Self.containsSelector),
                store.responds(to: Self.removeAllSelector)
            else { return nil }
            self.store = store
        }

        func replace(with urls: [URL]) {
            store.perform(Self.removeAllSelector)
            add(urls)
        }

        func add(_ urls: [URL]) {
            for url in urls {
                store.perform(Self.addSelector, with: url as NSURL)
            }
        }

        func contains(_ url: URL) -> Bool {
            let implementation = store.method(for: Self.containsSelector)
            let contains = unsafeBitCast(implementation, to: ContainsVisitedLink.self)
            return contains(store, Self.containsSelector, url as NSURL)
        }
    }
#endif
