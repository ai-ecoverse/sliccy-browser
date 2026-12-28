import Foundation

extension WebsiteDataRead: RequestAnswer {
    /// A website data reading's end changes no model: `CrestCore.readWebsiteData`
    /// hears it.
    @MainActor func apply(to state: CoreState) {}
}
