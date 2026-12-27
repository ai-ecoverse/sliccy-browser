import SwiftUI

/// A piece down a side of a preset's picture of a layout: a line across the
/// side in the Space's ink.
struct BrowserLayoutDiagramLine: View {
    var body: some View {
        Capsule().fill(.tertiary).frame(height: BrowserLayoutDiagramDot.stroke + 1)
    }
}
