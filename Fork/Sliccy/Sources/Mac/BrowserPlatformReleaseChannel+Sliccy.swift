#if SLICCY && os(macOS)
    import StoreKit

    /// The release line this build of Sliccy Browser came from, read as the
    /// iPhone and iPad app reads its own: the App Store signs the builds it
    /// sells for production, and every other build follows TestFlight.
    enum BrowserPlatformReleaseChannel {
        static func current() async -> BrowserReleasePage.Channel {
            if case .verified(let transaction)? = try? await AppTransaction.shared,
                transaction.environment == .production
            {
                return .appStore
            }
            return .testFlight
        }
    }
#endif
