import Foundation
import WebKit

/// Brings a profile's session cookies back when the app opens again, which
/// WebKit forgets as it quits. The binding tells it about each store on disk
/// it opens, never one in memory, and holds a page's loads until the store has
/// its cookies.
@MainActor
protocol WebKitSessionCookieKeeping: AnyObject {
    /// The binding opened `store`, the profile's store on disk.
    func storeOpened(_ store: WKWebsiteDataStore, forProfile profileID: UUID)

    /// Whether cookies are kept for the profile that its store may not have.
    func keepsCookies(forProfile profileID: UUID) -> Bool

    /// Runs `load` once the profile's store has its cookies: now, when nothing
    /// is being brought back.
    func whenRestored(forProfile profileID: UUID, _ load: @escaping @MainActor () -> Void)

    /// Forgets what is kept for the profile, runs `clear`, which clears data
    /// from its store, and then keeps what is left there.
    func clearing<Answer>(profile profileID: UUID, _ clear: @MainActor () async -> Answer) async -> Answer

    /// Forgets everything kept for a profile that is being erased.
    func forget(profile profileID: UUID)
}
