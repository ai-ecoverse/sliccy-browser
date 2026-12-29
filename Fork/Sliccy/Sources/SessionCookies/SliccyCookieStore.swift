#if SLICCY
    import Foundation
    import WebKit

    /// The cookies of one profile's store.
    @MainActor
    protocol SliccyCookieStore: AnyObject {
        func cookies() async -> [HTTPCookie]
        func set(_ cookie: HTTPCookie) async
        func delete(_ cookie: HTTPCookie) async
        /// Calls `changed` each time a cookie is set, replaced or deleted,
        /// until it is told to stop with nil.
        func observe(_ changed: (@MainActor () -> Void)?)
    }

    /// WebKit's own. It holds the store, so WebKit keeps the profile's session
    /// cookies, and tells of each change to them, while no page is open.
    final class SliccyWebKitCookieStore: NSObject, SliccyCookieStore, WKHTTPCookieStoreObserver {
        // MARK: - Variables

        private let store: WKWebsiteDataStore
        private var changed: (@MainActor () -> Void)?

        // MARK: - Initializers

        init(_ store: WKWebsiteDataStore) {
            self.store = store
        }

        // MARK: - Actions - Cookies

        func cookies() async -> [HTTPCookie] {
            await store.httpCookieStore.allCookies()
        }

        func set(_ cookie: HTTPCookie) async {
            await store.httpCookieStore.setCookie(cookie)
        }

        func delete(_ cookie: HTTPCookie) async {
            await store.httpCookieStore.deleteCookie(cookie)
        }

        func observe(_ changed: (@MainActor () -> Void)?) {
            if self.changed == nil, changed != nil { store.httpCookieStore.add(self) }
            if self.changed != nil, changed == nil { store.httpCookieStore.remove(self) }
            self.changed = changed
        }

        func cookiesDidChange(in _: WKHTTPCookieStore) {
            changed?()
        }
    }
#endif
