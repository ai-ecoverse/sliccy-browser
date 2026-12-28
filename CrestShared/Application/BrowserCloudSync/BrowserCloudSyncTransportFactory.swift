@MainActor
protocol BrowserCloudSyncTransportFactory: AnyObject {
    func makeTransport(
        reporting report: @escaping @Sendable (BrowserCloudTransportNews) async -> Void
    ) throws -> any BrowserCloudSyncTransport
}
