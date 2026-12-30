import Foundation
import Observation

/// One window's bar as this device lays it out: what a screen shows of it,
/// and the changes its editor makes. Making one does nothing by itself, since
/// SwiftUI makes models it never keeps.
@Observable
@MainActor
final class MobileBarModel {
    // MARK: - Types

    /// What a screen showed of a layout, kept until either changes.
    private struct Fit {
        let layout: BarLayout
        let facts: BarFacts
        let fitted: BarFitted
    }

    // MARK: - Variables

    let editing = MobileBarEditing()
    /// What the window last had room for, which an edit is measured against.
    @ObservationIgnored private(set) var facts: BarFacts?
    @ObservationIgnored private var fit: Fit?
    @ObservationIgnored private let core: CrestCore

    /// The bar to draw: the one a carried piece would leave, or the device's
    /// own. Nil until the core has said.
    var layout: BarLayout? { editing.preview ?? core.state.barLayout }

    var history: LayoutHistory { core.state.barLayoutHistory }

    /// What the window shows of the bar now, or nil before it has said what it
    /// has room for.
    var shown: BarFitted? { facts.flatMap(fitted) }

    /// The bars to start from, as this window would show them.
    var presets: [BarPresetOffer] {
        guard core.state.barLayout != nil, let facts else { return [] }
        return (try? core.query(OfferBarPresets(facts: facts)).presets) ?? []
    }

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
    }

    // MARK: - Actions - Drawing

    /// What a screen with room for `facts` shows of the bar.
    func fitted(_ facts: BarFacts) -> BarFitted? {
        guard let layout else { return nil }
        self.facts = facts
        if let fit, fit.layout == layout, fit.facts == facts { return fit.fitted }
        guard let fitted = try? core.query(FitBar(layout: layout, facts: facts)) else { return nil }
        fit = Fit(layout: layout, facts: facts, fitted: fitted)
        return fitted
    }

    // MARK: - Actions - Editing

    /// The device's bar as `edit` would leave it, and whether it has no room
    /// for that. Nothing changes.
    func tried(_ edit: BarEdit) -> BarEdited? {
        guard let layout = core.state.barLayout, let facts else { return nil }
        return try? core.query(EditBar(layout: layout, edit: edit, facts: facts))
    }

    /// Makes `edit` to the device's bar. False when it was refused; the
    /// editor shakes where the bar had no room.
    @discardableResult
    func change(_ edit: BarEdit) -> Bool {
        send { ChangeBarLayout(edit: edit, facts: facts, expectedRevision: $0) }
    }

    func apply(_ preset: BarPreset) {
        send { ApplyBarPreset(preset: preset, expectedRevision: $0) }
    }

    func undo() {
        send { UndoBarChange(expectedRevision: $0) }
    }

    func redo() {
        send { RedoBarChange(expectedRevision: $0) }
    }

    /// Sends the change `intent` makes to the bar as the core holds it now,
    /// and moves the buttons to where it puts them.
    @discardableResult
    private func send(_ intent: (Int64) -> some Intent) -> Bool {
        guard let revision = core.state.barLayout?.revision else { return false }
        var isMade = true
        CrestMotion.perform(.dragReorder) {
            do throws(Rejection) {
                _ = try core.send(intent(revision))
            } catch {
                editing.refuse()
                isMade = false
            }
        }
        return isMade
    }
}
