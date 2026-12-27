import Foundation

/// A change that ends one request, which `CrestCore` hands to whatever sent
/// the request and waits for it.
protocol RequestAnswer: CoreChange, Sendable {
    var requestID: UUID { get }
}

extension RequestAnswer {
    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        apply(to: core.state)
        batch.note(self, as: Self.self)
    }
}
