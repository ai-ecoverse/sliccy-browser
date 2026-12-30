import Foundation

/// Why the cloud transport stopped a step.
enum BrowserCloudSyncError: Error, Equatable {
    /// A change that arrived from another device could not be applied. Sync
    /// reports this instead of finishing a cycle that dropped records.
    case remoteChangeNotApplied(String)
    /// iCloud did not answer whether an account is signed in before the
    /// check's deadline.
    case accountCheckUnanswered
}

extension BrowserCloudSyncError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .remoteChangeNotApplied(let reason): reason
        case .accountCheckUnanswered:
            String(localized: "iCloud didn’t respond in time. Crest will retry automatically.")
        }
    }
}
