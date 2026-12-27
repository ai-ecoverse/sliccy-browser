import SwiftUI

/// What a piece's grabber draws in the layout editor: a paper stroke along
/// its line, edged in a hairline of ink with a soft shadow, as every grabber
/// in the editor is. It thickens under the pointer, turns Crest blue while
/// held, and red while its drag goes past where the piece stops.
struct BrowserLayoutEditorGripMark: View {
    // MARK: - Variables

    /// The line the grabber runs along, in its own coordinates.
    let path: Path
    let isHovered: Bool
    let isHeld: Bool
    let isAtLimit: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        let thickness =
            isHovered || isHeld ? BrowserLayoutEditorGrabber.hoverThickness : BrowserLayoutEditorGrabber.thickness
        let fill =
            isAtLimit
            ? BrowserLayoutEditorGrabber.limit
            : isHeld ? BrowserLayoutEditorGrabber.held : BrowserLayoutEditorGrabber.rest
        ZStack {
            path.stroke(
                BrowserLayoutEditorGrabber.edge,
                style: StrokeStyle(lineWidth: thickness, lineCap: .round, lineJoin: .round))
            path.stroke(
                fill,
                style: StrokeStyle(lineWidth: thickness - 2 * CrestLayout.hairline, lineCap: .round, lineJoin: .round))
        }
        .crestElevation(.grabber)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
