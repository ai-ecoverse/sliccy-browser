import Foundation

/// What a Space's identity views draw: its name, symbol and look, and whether
/// it asks for authentication. Read once from the Space, so a view draws the
/// same crest whichever form its caller holds the Space in.
struct BrowserSpaceIdentity: Equatable, Identifiable {
    // MARK: - Variables

    let id: UUID
    let profileID: UUID
    private(set) var name: String
    private(set) var symbol: String
    let accent: SpaceAccent
    private(set) var branding: SpaceBranding
    /// The look's paint where it came with the look, or nil for a draft's.
    private var ownPaint: SpacePaint?
    /// The Space shows only while this process holds the grant for its
    /// profile, as the core decides from its access policy.
    let requiresAuthentication: Bool

    /// Where the Space lives: its identity and profile.
    var assignment: BrowserSpaceRuntimeAssignment {
        BrowserSpaceRuntimeAssignment(spaceID: id, profileID: profileID)
    }

    /// The look's paint, as chosen whatever the windows dim.
    var paint: SpacePaint { ownPaint ?? branding.paint }

    /// The look with its paint.
    var look: PaintedLook { PaintedLook(look: branding, paint: paint) }

    // MARK: - Initializers

    /// A Space of the core's read model.
    @MainActor
    init(space: SpaceModel) {
        id = space.id
        profileID = space.profileID
        name = space.settings.name
        symbol = space.settings.symbol
        accent = space.settings.accent
        branding = space.settings.look
        ownPaint = space.settings.paint
        requiresAuthentication = space.settings.requiresAuthentication
    }

    /// A Space of a manual setup, before the setup makes it: the name it
    /// shows and the look it takes, asking for no authentication.
    init(draft space: SetupDraftSpace) {
        id = space.spaceID
        profileID = space.profileID
        name = space.shownName
        symbol = space.customization.symbol
        accent = space.customization.accent
        branding = space.customization.branding
        requiresAuthentication = false
    }

    /// A Space of the Dock icon's menu, as the core answered it, wearing the
    /// lock while this process holds no grant for it.
    init(dockSpace space: DockMenuSpace) {
        id = space.spaceID
        profileID = space.profileID
        name = space.name
        symbol = space.symbol
        accent = space.accent
        branding = space.look
        requiresAuthentication = space.isLocked
    }

    /// A crest from a Settings option carries the look the core resolved for it.
    init(crest: SpaceCrestMenuIcon, name: String) {
        let identity = UUID()
        id = identity
        profileID = identity
        self.name = name
        symbol = crest.symbol
        accent = .indigo
        branding = crest.branding
        ownPaint = crest.paint
        requiresAuthentication = false
    }

    // MARK: - Actions - Drafting

    /// This identity as a draft shows it before it is saved: named `name` and
    /// wearing `branding` and `symbol`.
    func wearing(_ branding: SpaceBranding, symbol: String, name: String) -> BrowserSpaceIdentity {
        var draft = self
        draft.branding = branding
        draft.ownPaint = nil
        draft.symbol = symbol
        draft.name = name
        return draft
    }
}

/// A Space as a picker or identity view draws it, whatever form the caller
/// holds it in: the read model's Space, or the identity of one no session
/// holds yet, such as a setup draft.
@MainActor
protocol BrowserSpaceIdentifying: Identifiable where ID == UUID {
    var identity: BrowserSpaceIdentity { get }
}

extension BrowserSpaceIdentity: BrowserSpaceIdentifying {
    var identity: BrowserSpaceIdentity { self }
}

extension SpaceModel: BrowserSpaceIdentifying {
    var identity: BrowserSpaceIdentity { BrowserSpaceIdentity(space: self) }
}
