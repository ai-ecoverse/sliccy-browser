import Foundation

extension CloudArrivalsTaken {
    /// A receipt for the cloud transport; what the session took reaches the
    /// read model through the wake.
    @MainActor func apply(to state: CoreState) {}

    func note(in receipts: inout CloudTransportReceipts) {
        receipts.taken = records
    }
}
