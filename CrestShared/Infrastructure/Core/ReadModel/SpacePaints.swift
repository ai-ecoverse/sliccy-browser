import Foundation

/// How a workspace's Spaces draw while the windows dim Space colors: each
/// look with its colors dimmed as far as the device asks and the paint made
/// from it, as the core answers them for the whole workspace at once.
///
/// It asks the first time a dimmed look is drawn, so a device that never dims
/// never asks, and again only once a batch of the core's changes moved the
/// dimming, a look or the Spaces. A Space whose dimmed look changed then
/// tells its own readers, and no other does.
@MainActor
final class SpacePaints {
    // MARK: - Types

    /// What the answers follow, so a change to anything else asks nothing.
    private struct Basis: Equatable {
        let dimming: Double
        let looks: [UUID: SpaceBranding]
    }

    // MARK: - Variables

    private unowned let workspace: WorkspaceModel
    private weak var core: CrestCore?
    private var looks: [UUID: PaintedLook] = [:]
    /// Whether `looks` holds what the core would answer now. It lapses while
    /// the windows draw every Space as chosen.
    private var isCurrent = false
    /// What `looks` was last brought up to date with, or nil when a view's
    /// first read filled it.
    private var basis: Basis?

    // MARK: - Initializers

    init(workspace: WorkspaceModel) {
        self.workspace = workspace
    }

    // MARK: - Actions - Connecting

    /// Asks `core` for the workspace's Spaces from now on. A workspace never
    /// connected dims nothing.
    func connect(to core: CrestCore) {
        guard self.core !== core else { return }
        self.core = core
        core.follow(DimmedSpaces(workspaceID: workspace.id), owner: self) { [weak self] in self?.refresh() }
    }

    // MARK: - Actions - Reading

    /// The Space's dimmed look, or nil for a Space that joined in the batch
    /// being applied, whose readers hear of it once the batch ends.
    func dimmed(_ spaceID: UUID) -> PaintedLook? {
        if !isCurrent, let core {
            looks = ask(core) ?? looks
            basis = nil
            isCurrent = true
        }
        return looks[spaceID]
    }

    // MARK: - Actions - Refreshing

    private func refresh() {
        guard isCurrent, let core else { return }
        guard BrowserDeviceAppearanceStore.shared.dimsSpaceColors else {
            isCurrent = false
            return
        }
        let spaces = workspace.spaces.models
        let basis = Basis(
            dimming: core.state.deviceAppearance.darkSpaceDimming,
            looks: Dictionary(spaces.map { ($0.id, $0.settings.look) }, uniquingKeysWith: { first, _ in first }))
        guard basis != self.basis, let answer = ask(core) else { return }
        self.basis = basis
        let old = looks
        looks = answer
        for space in spaces where old[space.id] != answer[space.id] { space.dimmedLookChanged() }
    }

    /// The core's answer by Space, or nil once the workspace closed, whose
    /// Spaces keep the looks they last drew.
    private func ask(_ core: CrestCore) -> [UUID: PaintedLook]? {
        guard let answer = try? core.query(DimmedSpaces(workspaceID: workspace.id)) else { return nil }
        return Dictionary(answer.spaces.map { ($0.spaceID, $0.shown) }, uniquingKeysWith: { first, _ in first })
    }
}
