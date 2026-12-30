import SwiftUI

/// Native scrolling is the clock on touch devices. This non-observable adapter
/// publishes geometry to presentation leaves without invalidating sidebar rows.
@MainActor
final class TouchSpacePagerProgress {
    // MARK: - Static Variables

    /// How far from a Space, in points, still counts as on it: what rounding
    /// to pixels leaves. The page follows the pager, so more would show.
    private static let restTolerance: CGFloat = 0.4

    // MARK: - Variables

    private var phase: SpacePagerPresentation.Phase = .idle
    private var generation: UInt = 0
    private var position: CGFloat?
    /// The place last told to what follows the pager.
    private var published: CGFloat?
    /// How wide a page is, in points.
    private var pageWidth: CGFloat = 0
    private var destinationIndex: Int?
    /// Whether a person drives the scroll under way, or drove the last one to
    /// come to rest. Keyboard focus scrolls the pager too, to show an item it
    /// moved to on another Space's page, and that must never choose the Space.
    private(set) var isPersonDriven = true
    /// Whether the slide about to start goes to a Space the person chose in
    /// the switcher, which the pager selects once it lands, as after a swipe.
    private var commitsChoice = false

    // MARK: - Actions - Choosing

    /// Has the slide the pager starts next, or the one under way, select the
    /// Space it lands on.
    func choose() {
        if phase == .idle {
            commitsChoice = true
        } else {
            isPersonDriven = true
        }
    }

    // MARK: - Actions - Scrolling

    func update(position: CGFloat, pageWidth: CGFloat, ids: [UUID], presentation: SpacePagerPresentation?) {
        guard position.isFinite, !ids.isEmpty else { return }
        self.pageWidth = pageWidth
        if let previous = self.position, abs(position - previous) > 0.000_001 {
            destinationIndex = Int(position.rounded(position > previous ? .up : .down))
        }
        self.position = min(CGFloat(ids.count - 1), max(0, position))
        publish(ids: ids, presentation: presentation)
    }

    func update(phase: ScrollPhase, ids: [UUID], presentation: SpacePagerPresentation?) {
        let next: SpacePagerPresentation.Phase =
            switch phase {
            case .idle: .idle
            case .tracking, .interacting: .tracking
            case .decelerating, .animating: .settling
            @unknown default: .idle
            }
        if next == .tracking && self.phase != .tracking { generation &+= 1 }
        if next == .tracking {
            isPersonDriven = true
        } else if self.phase == .idle && next == .settling {
            isPersonDriven = commitsChoice
        }
        commitsChoice = false
        self.phase = next
        publish(ids: ids, presentation: presentation)
    }

    /// Whether the pager rests on the Space `spaceID`, where `ids` is the
    /// order it runs along.
    func rests(on spaceID: UUID, ids: [UUID]) -> Bool {
        phase == .idle && position != nil && !hasStrayed(from: spaceID, ids: ids)
    }

    /// Whether the pager rests anywhere but on the Space `spaceID`, where
    /// `ids` is the order it runs along. No person and no slide leaves it
    /// there: the window's layout moved it.
    func hasStrayed(from spaceID: UUID, ids: [UUID]) -> Bool {
        guard phase == .idle, let position, let index = ids.firstIndex(of: spaceID) else { return false }
        return !stands(position, on: index)
    }

    private func stands(_ position: CGFloat, on index: Int) -> Bool {
        abs(position - CGFloat(index)) * pageWidth <= Self.restTolerance
    }

    /// The Spaces a scroll under way has on screen, where `ids` is the order
    /// it runs along. None at rest: a place between two Spaces is then only
    /// the window's layout passing through.
    func spacesPassed(ids: [UUID]) -> Set<UUID> {
        guard phase != .idle, let position, !ids.isEmpty else { return [] }
        return [ids[Int(position.rounded(.down))], ids[Int(position.rounded(.up))]]
    }

    // MARK: - Actions - Presentation

    /// Tells what follows the pager where it is. A pager at rest between two
    /// Spaces is only on its way through a change of the window's layout, so
    /// what follows it stays on the Space it was on.
    private func publish(ids: [UUID], presentation: SpacePagerPresentation?) {
        guard var position, !ids.isEmpty else { return }
        if phase == .idle, !stands(position, on: Int(position.rounded())) {
            position = min(CGFloat(ids.count - 1), (published ?? position).rounded())
        }
        published = position
        let nearest = min(
            ids.count - 1,
            max(0, phase == .idle ? Int(position.rounded()) : destinationIndex ?? Int(position.rounded())))
        presentation?.publish(
            .init(
                generation: generation, spaceIDs: ids,
                position: position, phase: phase, destinationID: ids[nearest]))
    }
}
