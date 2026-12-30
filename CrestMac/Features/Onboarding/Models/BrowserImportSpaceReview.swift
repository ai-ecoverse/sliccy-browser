import Foundation

/// One Space of the review the core holds, as the review views draw it: the
/// person's choices for the Space the browser brought and what the core says
/// they mean. It holds nothing of its own; the flow
/// builds it from the core's review each time the review changes.
struct BrowserImportSpaceReview: Identifiable, Equatable {
    // MARK: - Variables

    let record: SetupReviewSpace

    var id: UUID { record.source.id }
    var isIncluded: Bool { record.included }
    /// The extensions the Space offers to install, and those left on.
    var extensions: [ImportExtension] { record.extensions }
    var includedExtensionIDs: Set<String> { Set(record.includedExtensionIDs) }
    var includedTabIDs: Set<UUID> { Set(record.includedTabIDs) }
    /// The existing Space the reviewed Space joins, or nil for a new Space.
    var destinationSpaceID: UUID? {
        record.destinationID
    }
    /// The name, symbol and look the Space takes.
    var customization: SpaceCustomization { record.customization }
    /// The group the Space comes into: the primary of the workspace's group
    /// it joins, or else the reviewed Space that leads the Spaces it shared a
    /// session with where it came from, or itself.
    var groupID: UUID { record.joinsGroupOf ?? record.source.membership?.primaryID ?? record.source.id }

    // MARK: - Initializers

    init(_ record: SetupReviewSpace) {
        self.record = record
    }
}
