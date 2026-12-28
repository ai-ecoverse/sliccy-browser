@MainActor
final class CloudKitBrowserCloudSyncTransportFactory: BrowserCloudSyncTransportFactory {
    private let configuration: BrowserCloudSyncConfiguration
    private let core: CrestCore

    init(
        configuration: BrowserCloudSyncConfiguration,
        core: CrestCore
    ) {
        self.configuration = configuration
        self.core = core
    }

    func makeTransport(
        reporting report: @escaping @Sendable (BrowserCloudTransportNews) async -> Void
    ) throws -> any BrowserCloudSyncTransport {
        try BrowserCloudSyncEngine(configuration: configuration, core: core, report: report)
    }
}
