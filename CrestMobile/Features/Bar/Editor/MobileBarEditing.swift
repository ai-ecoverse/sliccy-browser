import SwiftUI

/// What the editor of a window's bar is doing now: which piece is selected,
/// and which one a finger carries.
///
/// The editor takes every touch itself and finds what it met by the frames
/// the pieces report. A piece carried from the row into the address is drawn
/// anew there, so a drag of its own would end under the finger.
@Observable
@MainActor
final class MobileBarEditing {
    // MARK: - Types

    /// A piece a finger picked up.
    struct Carry {
        let spot: MobileBarSpot
        /// Where it stood, which it leaves without a jump.
        let start: CGRect
        /// What the screen showed then. What the bar leaves out keeps to this
        /// until the piece is let go.
        let fitted: BarFitted
        let stage: MobileBarStage
        /// Whether it was let go and glides to where it stays.
        var isSettling = false

        var piece: BarPiece { spot.piece }
    }

    // MARK: - Static Variables

    /// How far past its edge a small piece takes a touch.
    private static let touchReach: CGFloat = 8
    /// How far in from a piece's corner its remove badge has its middle.
    private static let badgeInset: CGFloat = 6

    // MARK: - Variables

    private(set) var isActive = false
    /// The screen the bar is arranged on, as the editor over the page has it.
    var stage: MobileBarStage?
    /// The piece a tap selected, which shows a remove badge.
    private(set) var selection: BarPiece?
    /// The bar as the piece being carried would leave it.
    private(set) var preview: BarLayout?
    /// How often the bar had no room for a change, each of which shakes it.
    private(set) var refusals = 0
    private(set) var carry: Carry?
    /// How far the finger has taken the piece, which only the piece reads.
    private(set) var travel = CGSize.zero
    private var frames = MobileBarFrames()
    @ObservationIgnored private var aim: MobileBarAim?
    /// How far the finger had gone when it picked the piece up.
    @ObservationIgnored private var travelAtPickUp = CGSize.zero

    // MARK: - Actions - Opening and closing

    func begin() {
        CrestMotion.perform(.toolbar) { isActive = true }
    }

    func end() {
        guard isActive else { return }
        CrestMotion.perform(.toolbar) {
            isActive = false
            selection = nil
            preview = nil
            carry = nil
        }
        aim = nil
    }

    /// Says that the bar would not take the last change.
    func refuse() {
        preview = nil
        refusals += 1
    }

    // MARK: - Actions - Reading

    /// Whether `piece` is off the bar, under a finger or on its way back.
    func isCarrying(_ piece: BarPiece) -> Bool { carry?.piece == piece }

    /// Whether a finger has `piece` now.
    func isHolding(_ piece: BarPiece) -> Bool { isCarrying(piece) && carry?.isSettling == false }

    /// The pieces to show as left out of the bar.
    func unplaced(in shown: BarFitted?) -> [BarPiece] {
        guard let carry, !carry.isSettling else { return shown?.unplaced ?? [] }
        return carry.fitted.unplaced
    }

    /// Where the selected piece stands in the bar or its column.
    func selectedFrame(in shown: BarFitted?) -> CGRect? {
        guard let selection, let shown else { return nil }
        let spot = MobileBarSpot(of: selection, in: shown)
        return spot.place == .tray ? nil : frames[spot]
    }

    /// Where the selected piece's remove badge takes a touch, or nil for the
    /// address, which stays.
    func removeFrame(in shown: BarFitted?, layoutDirection: LayoutDirection) -> CGRect? {
        guard selection != .address, let frame = selectedFrame(in: shown) else { return nil }
        let size = CrestLayout.minimumHitTarget
        let x = layoutDirection == .rightToLeft ? frame.minX + Self.badgeInset : frame.maxX - Self.badgeInset
        return CGRect(x: x - size / 2, y: frame.minY + Self.badgeInset - size / 2, width: size, height: size)
    }

    /// Where the carried piece is now: under the finger, or once it was let go
    /// where it stays.
    func carriedFrame(in shown: BarFitted?) -> CGRect? {
        guard let carry else { return nil }
        let held = carry.start.offsetBy(dx: travel.width, dy: travel.height)
        guard carry.isSettling, let shown else { return held }
        let spot = MobileBarSpot(of: carry.piece, in: shown)
        guard let frame = frames[spot] else { return held }
        // A toolbar of the system's may not say where its buttons are.
        return spot.place == .column && !carry.stage.columnStrip.intersects(frame) ? held : frame
    }

    // MARK: - Actions - Frames

    func place(_ spot: MobileBarSpot, at frame: CGRect, from source: Namespace.ID) {
        frames.keep(frame, of: spot, from: source)
    }

    func forget(_ spot: MobileBarSpot, from source: Namespace.ID) {
        frames.forget(spot, from: source)
    }

    /// What of the bar or of what it leaves out is under `point`. The buttons
    /// at the address's ends come before the address they stand in.
    private func touched(at point: CGPoint, in shown: BarFitted) -> MobileBarSpot? {
        let ends = [shown.lead, shown.trail].compactMap { $0 }
        let buttons =
            (shown.before + shown.after + ends).map { MobileBarSpot(.bar, $0) }
            + shown.column.map { MobileBarSpot(.column, $0) } + shown.unplaced.map { MobileBarSpot(.tray, $0) }
        let nearest =
            buttons
            .compactMap { spot in frames[spot].map { (spot: spot, frame: $0) } }
            .filter { $0.frame.insetBy(dx: -Self.touchReach, dy: -Self.touchReach).contains(point) }
            .min { $0.frame.distance(to: point) < $1.frame.distance(to: point) }
        if let nearest { return nearest.spot }
        let address = MobileBarSpot(.bar, .address)
        return frames[address]?.contains(point) == true ? address : nil
    }

    // MARK: - Actions - Tapping

    /// A tap adds a piece the bar leaves out, takes out the selected one on
    /// its badge, and otherwise selects.
    func tap(at point: CGPoint, on bar: MobileBarModel, layoutDirection: LayoutDirection) {
        guard isActive, let shown = bar.shown else { return }
        if let selection, removeFrame(in: shown, layoutDirection: layoutDirection)?.contains(point) == true {
            select(nil)
            bar.change(.takeOutOfBar(TakeOutOfBar(piece: selection)))
            return
        }
        let spot = touched(at: point, in: shown)
        guard let spot, spot.place == .tray else {
            return select(spot?.piece == selection ? nil : spot?.piece)
        }
        select(nil)
        bar.change(.addToBar(AddToBar(piece: spot.piece)))
    }

    private func select(_ piece: BarPiece?) {
        guard piece != selection else { return }
        CrestMotion.perform(.selection) { selection = piece }
    }

    // MARK: - Actions - Carrying

    /// Follows a finger that went `travel` from `point`, picking up what it
    /// started on. The bar parts for the piece as it goes.
    func carry(from point: CGPoint, by travel: CGSize, on bar: MobileBarModel, stage: MobileBarStage) {
        guard isActive else { return }
        if carry?.isSettling != false {
            guard pickUp(at: point, on: bar, stage: stage) else { return }
            travelAtPickUp = travel
        }
        self.travel = CGSize(
            width: travel.width - travelAtPickUp.width, height: travel.height - travelAtPickUp.height)
        guard aim?.move(by: self.travel) == true else { return }
        let answer = aim?.edit.flatMap(bar.tried)
        CrestMotion.perform(.dragReorder) { preview = answer?.isFull == false ? answer?.layout : nil }
    }

    private func pickUp(at point: CGPoint, on bar: MobileBarModel, stage: MobileBarStage) -> Bool {
        guard let shown = bar.shown, let spot = touched(at: point, in: shown), let start = frames[spot] else {
            return false
        }
        aim = MobileBarAim(
            spot, at: start, in: shown, frames: frames, hasColumn: (bar.facts?.columnRoom ?? 0) > 0, on: stage)
        travel = .zero
        carry = Carry(spot: spot, start: start, fitted: shown, stage: stage)
        select(nil)
        return true
    }

    /// Lets the piece go where it is, which keeps the change.
    func drop(on bar: MobileBarModel) {
        guard carry?.isSettling == false else { return }
        let edit = aim?.edit
        settle { if let edit { bar.change(edit) } }
    }

    /// Puts the piece back where it was, as a drag the system ended does.
    func putBack() {
        guard carry?.isSettling == false else { return }
        settle {}
    }

    private func settle(_ change: () -> Void) {
        aim = nil
        CrestMotion.perform(.dragReorder) {
            change()
            preview = nil
            carry?.isSettling = true
        }
    }

    /// The piece is where it stays, and the bar shows it itself again.
    func settled() {
        guard carry?.isSettling == true else { return }
        CrestMotion.perform(.dragPreview) { carry = nil }
    }
}

extension CGRect {
    /// How far `point` is from the middle.
    fileprivate func distance(to point: CGPoint) -> CGFloat {
        hypot(midX - point.x, midY - point.y)
    }
}
