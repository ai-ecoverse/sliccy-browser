/// What a running transport says of itself, before the controller names the
/// attempt the transport started for.
struct BrowserCloudTransportNews: Sendable {
    // MARK: - Static Variables

    static let syncing = Self(report: .syncing)
    static let idle = Self(report: .idle)
    static let pausedForAccountConfirmation = Self(report: .pausedForAccountConfirmation)
    static let accountChanged = Self(report: .accountChanged)
    static let cloudDataRemoved = Self(report: .cloudDataRemoved)

    // MARK: - Variables

    let report: CloudTransportReport
    var message: String?
    var recordCount = 0
    var requiresAppUpdate = false

    // MARK: - Actions - Making

    static func failed(_ message: String) -> Self {
        Self(report: .failed, message: message)
    }

    static func fetched(_ recordCount: Int) -> Self {
        Self(report: .fetched, recordCount: recordCount)
    }

    static func uploaded(_ recordCount: Int) -> Self {
        Self(report: .uploaded, recordCount: recordCount)
    }

    /// Records that arrived but could not be read, so they were left in iCloud
    /// rather than applied. `requiresAppUpdate` means a newer build wrote them.
    static func skippedRecords(_ recordCount: Int, requiresAppUpdate: Bool) -> Self {
        Self(report: .skippedRecords, recordCount: recordCount, requiresAppUpdate: requiresAppUpdate)
    }
}
