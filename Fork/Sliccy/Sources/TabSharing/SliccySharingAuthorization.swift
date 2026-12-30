#if SLICCY
    import Foundation

    /// Whether tab sharing may reach iCloud now, as the core's iCloud sync
    /// decides for the account signed in: sharing follows Crest's sync, so it
    /// never writes to an account the person hasn't settled yet.
    struct SliccySharingAuthorization: Equatable, Sendable {
        // MARK: - Static Variables

        /// Sync runs with the current account: tabs are fetched, published and
        /// sent.
        static let allowed = SliccySharingAuthorization(sharesTabs: true, withdrawsRecord: false)
        /// The person turned Sync with iCloud off: this device's record leaves
        /// iCloud and nothing else is read or written.
        static let off = SliccySharingAuthorization(sharesTabs: false, withdrawsRecord: true)
        /// Sync is on but can't run with the current account yet: the account
        /// is changing or unavailable, its check hasn't answered, or the person
        /// hasn't chosen which copy to keep. Nothing is read or written.
        static let paused = SliccySharingAuthorization(sharesTabs: false, withdrawsRecord: false)

        /// The phases in which the core syncs with the current account.
        private static let syncingPhases: Set<CloudSyncPhase> = [.ready, .syncing, .waitingToUpload]

        // MARK: - Variables

        let sharesTabs: Bool
        let withdrawsRecord: Bool

        // MARK: - Actions - Deciding

        /// What `cloudSync` and `core`'s cloud transport allow now. A transport
        /// that waits for the person's decision about an account change, or
        /// one the core can't answer for, pauses sharing.
        @MainActor
        static func of(_ cloudSync: BrowserCloudSyncController, core: CrestCore) -> SliccySharingAuthorization {
            guard cloudSync.isEnabled else { return .off }
            guard cloudSync.accountState == .available, syncingPhases.contains(cloudSync.phase),
                let transport = try? core.query(CloudTransport()), !transport.awaitsAccountDecision
            else { return .paused }
            return .allowed
        }
    }
#endif
