import Foundation
import Observation

/// Updates the existing preview tree instead of replacing its hosting root on
/// every pointer sample, which also reinstalled the entire SwiftUI environment.
@Observable
@MainActor
final class BrowserDragPreviewWindowPresentation {
    var content: BrowserDragPreviewWindowContent?
    var canvasFrame: CGRect
    /// The parts a carried tab floats out of a row too short for them, which
    /// stand still in the window while the lift's art follows the pointer,
    /// and go as the lift lands.
    var floatingParts: BrowserSidebarTabDrop.Highlight?
    /// Whether the person asks for less motion, which the parts fade by.
    var reducesMotion = false

    init(content: BrowserDragPreviewWindowContent?, canvasFrame: CGRect) {
        self.content = content
        self.canvasFrame = canvasFrame
    }
}
