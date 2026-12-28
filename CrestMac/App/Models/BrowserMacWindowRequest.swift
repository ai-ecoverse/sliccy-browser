import Foundation

/// A browser window to open, by its identity in the core; the application
/// owns the workspace it shows.
struct BrowserMacWindowRequest: Hashable, Identifiable {
    // MARK: - Static Variables

    /// The initial normal browser window, whose identity stays the same
    /// across launches.
    static let initial = BrowserMacWindowRequest(id: BrowserFixedIDs.initialWindow, kind: .normal)

    // MARK: - Types

    enum Kind { case normal, temporary }

    // MARK: - Variables

    let id: UUID
    let kind: Kind
    var sourceWindowID: UUID?
    var sourceAssignment: BrowserSpaceRuntimeAssignment?
    /// The Space a window an extension asked for opens on. It shows no tab
    /// until the extension's own arrives, and it is never kept.
    var extensionSpaceID: UUID?

    // MARK: - Initializers

    static func normal(sourceWindowID: UUID?) -> Self {
        Self(id: UUID(), kind: .normal, sourceWindowID: sourceWindowID)
    }

    static func temporary(sourceWindowID: UUID?, assignment: BrowserSpaceRuntimeAssignment) -> Self {
        Self(
            id: UUID(), kind: .temporary,
            sourceWindowID: sourceWindowID, sourceAssignment: assignment)
    }

    /// The window opened under `id` for a window an extension asked for, on
    /// the Space `spaceID`.
    static func extensionWindow(_ id: UUID, space spaceID: UUID) -> Self {
        Self(id: id, kind: .normal, extensionSpaceID: spaceID)
    }

    /// The request a normal window kept under `id` reopens with.
    static func reopening(_ id: UUID) -> Self {
        id == initial.id ? initial : Self(id: id, kind: .normal)
    }
}
