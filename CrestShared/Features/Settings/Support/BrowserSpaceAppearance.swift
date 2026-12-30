import Foundation

/// How a Space looks, held apart from it, for the appearance previews that
/// dress a sample sidebar in its look: its identity and look, and the folder
/// whose color and icon the sample folder wears. Read once from the read
/// model's Space.
struct BrowserSpaceAppearance: Equatable, Identifiable {
    // MARK: - Variables

    let identity: BrowserSpaceIdentity
    /// The Space's first folder, or nil for a Space that holds none.
    let leadingFolder: FolderState?

    var id: UUID { identity.id }
    var branding: SpaceBranding { identity.branding }
    /// The look as chosen, which every preview shows whatever the windows dim.
    var look: PaintedLook { identity.look }

    // MARK: - Initializers

    /// A Space of the read model.
    @MainActor
    init(space: SpaceModel) {
        identity = space.identity
        leadingFolder = space.folders.models.first?.value
    }
}
