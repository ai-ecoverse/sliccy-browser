import SwiftUI

/// Whether a side or bar that hides off its edge of the window shows, and
/// what keeps it out.
///
/// It comes out when the pointer reaches its edge, or when something in it
/// needs an answer, and stays out as a hidden sidebar does: while the pointer
/// holds it, as `BrowserSurfaceHoverTracker` sees it. It goes a moment after
/// nothing keeps it out, so a pointer that strays off it doesn't lose it.
@MainActor
@Observable
final class BrowserLayoutEdgeReveal {
    // MARK: - Static Variables

    /// How long it waits after the last thing that kept it out before it
    /// hides.
    private static let hideDelay = Duration.milliseconds(450)

    // MARK: - Variables

    /// Whether it shows over the page.
    private(set) var isRevealed: Bool {
        get { observed(\.isRevealedStorage, as: \.isRevealed) }
        set { publish(newValue, into: \.isRevealedStorage, as: \.isRevealed) }
    }
    @ObservationIgnored private var isRevealedStorage = false
    /// How far from its edge it stands while it shows: past the system's title
    /// bar, which slides down over the top of a window in full screen along
    /// with the menu bar. It keeps that place until it has gone again, so it
    /// stays under a pointer that came down to it as the title bar goes.
    private(set) var clearance: CGFloat {
        get { observed(\.clearanceStorage, as: \.clearance) }
        set { publish(newValue, into: \.clearanceStorage, as: \.clearance) }
    }
    @ObservationIgnored private var clearanceStorage: CGFloat = 0
    /// How much of the window along its edge the system covers now.
    @ObservationIgnored private var coveredDepth: CGFloat = 0
    /// Whether it came out for the pointer reaching its edge.
    private(set) var isRevealedByPointer = false
    /// Whether the pointer holds it out.
    @ObservationIgnored private var isHeld = false
    /// Whether something in it waits for an answer, such as a site's request.
    @ObservationIgnored private var isNeeded = false
    @ObservationIgnored private var hiding: Task<Void, Never>?

    // MARK: - Mutators

    /// The pointer reached its edge of the window.
    func reach() {
        isRevealedByPointer = true
        reveal()
    }

    /// The pointer holds it out, or lets go of it.
    func hold(_ holds: Bool) {
        isHeld = holds
        if holds { reveal() } else { hideSoon() }
    }

    /// Something in it needs an answer, or no longer does.
    func need(_ needs: Bool) {
        isNeeded = needs
        if needs { reveal() } else { hideSoon() }
    }

    /// The system covers `depth` of the window along its edge, or none of it.
    func cover(depth: CGFloat) {
        coveredDepth = depth
        if isRevealed { clearance = max(clearance, depth) }
    }

    /// Puts it away at once, as when its region no longer hides or is gone.
    func end() {
        isHeld = false
        isNeeded = false
        hide()
    }

    private func reveal() {
        hiding?.cancel()
        hiding = nil
        if !isRevealed { clearance = coveredDepth }
        isRevealed = true
    }

    private func hideSoon() {
        guard isRevealed, !isHeld, !isNeeded else { return }
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: Self.hideDelay)
            guard !Task.isCancelled, let self, !self.isHeld, !self.isNeeded else { return }
            self.hide()
        }
    }

    private func hide() {
        hiding?.cancel()
        hiding = nil
        isRevealedByPointer = false
        isRevealed = false
    }
}

extension BrowserLayoutEdgeReveal: BrowserStoreFirstObservable {}
