import SwiftUI

/// The window's top field and its suggestion list share one palette. The
/// palette owns the query and its lifetime, even when there are no rows.
@MainActor
@Observable
final class BrowserAddressEdit {
    // MARK: - Types

    private enum Phase {
        case idle, opening, editing, closing
    }

    // MARK: - Variables

    private(set) var model: BrowserCommandPaletteModel?
    private var phase = Phase.idle
    var isOpening: Bool { phase == .opening }
    var isClosing: Bool { phase == .closing }
    var isCollapsing: Bool { isClosing || model?.defersResults == true }

    var resultsHeight: CGFloat = 0
    private var reduceMotion = false
    private var leftAtOpen = false

    var alignsLeft: Bool {
        model == nil ? BrowserDeviceAppearanceStore.shared.address.alignsLeft : leftAtOpen
    }

    var showsResults: Bool {
        guard let model else { return false }
        return isCollapsing || model.requestedResults && (!model.groups.isEmpty || !model.providerChips.isEmpty)
    }

    var selectedResult: BrowserCommandPaletteItem? {
        guard showsResults, !isCollapsing, let model, model.items.indices.contains(model.selectedResultIndex) else {
            return nil
        }
        return model.items[model.selectedResultIndex]
    }

    var textAnimation: Animation {
        alignsLeft ? CrestMotion.leftAddressEdit : CrestMotion.addressEdit
    }

    // MARK: - Actions - Motion

    func surfaceAnimation(reduceMotion: Bool) -> Animation? {
        BrowserCommandSurfaceMorph.commandPaletteAnimation(reduceMotion: reduceMotion)
    }

    // MARK: - Mutators

    func begin(_ palette: BrowserCommandPaletteModel, reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        leftAtOpen = BrowserDeviceAppearanceStore.shared.address.alignsLeft
        model = palette
        phase = surfaceAnimation(reduceMotion: reduceMotion) == nil ? .editing : .opening
    }

    func finishOpening(_ palette: BrowserCommandPaletteModel) {
        if model === palette, isOpening { phase = .editing }
    }

    /// Escape can put the list away without resigning the native editor.
    func escape(_ palette: BrowserCommandPaletteModel) {
        guard model === palette, !isClosing else { return }
        if showsResults && !isCollapsing {
            collapse(palette, keepingFocus: true)
            palette.restoreOpeningAddress()
        } else if palette.restoreOpeningAddress() {
            palette.hideResults()
        } else {
            dismiss(palette)
        }
    }

    func dismiss(_ palette: BrowserCommandPaletteModel) {
        guard model === palette, !isClosing else { return }
        collapse(palette, keepingFocus: false)
    }

    /// Goes on editing when the address is opened again while it closes.
    func reopen() {
        if isClosing { phase = .editing }
    }

    /// Keep the outline mounted until its bottom edge reaches the field.
    /// A second Escape can finish editing while the first collapse is running.
    private func collapse(_ palette: BrowserCommandPaletteModel, keepingFocus: Bool) {
        guard !isCollapsing, showsResults, resultsHeight > 0, surfaceAnimation(reduceMotion: reduceMotion) != nil else {
            if keepingFocus { palette.hideResults() } else { palette.dismiss() }
            return
        }
        let token = UUID()
        withAnimation(CrestMotion.addressResultsDismissal, completionCriteria: .removed) {
            if keepingFocus { palette.hideResults(until: token) } else { phase = .closing }
        } completion: {
            guard self.model === palette else { return }
            if keepingFocus { palette.resumeResults(token) } else if self.isClosing { palette.dismiss() }
        }
    }

    func end(_ palette: BrowserCommandPaletteModel) {
        guard model === palette else { return }
        phase = .idle
        resultsHeight = 0
        model = nil
    }
}

extension EnvironmentValues {
    @Entry var browserAddressEdit: BrowserAddressEdit? = nil
}
