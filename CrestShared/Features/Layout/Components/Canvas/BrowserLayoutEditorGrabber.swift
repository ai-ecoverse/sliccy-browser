import SwiftUI

/// A grabber in the layout editor, on an edge a drag moves: a piece's, a
/// side's or a bar's, or a closed edge's, which a drag inward opens. A
/// paper stroke edged in a hairline of ink with a soft shadow, so it reads
/// on a Space's colours and on the page alike; it thickens under the
/// pointer and turns Crest blue while held or while its region is picked,
/// and red while its drag goes past where its region stops.
struct BrowserLayoutEditorGrabber: View {
    // MARK: - Static Variables

    /// How thick the stroke is at rest, and under the pointer or held.
    static let thickness: CGFloat = 6
    static let hoverThickness: CGFloat = 7
    /// The paper it is at rest, and the blue it turns while held.
    static let rest = CrestBrandPalette.paper
    static let held = CrestBrandPalette.crestBlue
    /// The red it turns past where its region stops.
    static let limit = CrestColor.danger
    /// The hairline round it.
    static let edge = CrestBrandPalette.ink.opacity(0.32)

    // MARK: - Variables

    /// Whether the stroke runs down a vertical edge.
    let isVertical: Bool
    let length: CGFloat
    let isHovered: Bool
    let isHeld: Bool
    var isAtLimit = false

    // MARK: - Actions - Presentation

    var body: some View {
        let thickness = isHovered || isHeld ? Self.hoverThickness : Self.thickness
        Capsule()
            .fill(isAtLimit ? Self.limit : isHeld ? Self.held : Self.rest)
            .overlay { Capsule().strokeBorder(Self.edge, lineWidth: CrestLayout.hairline) }
            .frame(width: isVertical ? thickness : length, height: isVertical ? length : thickness)
            .crestElevation(.grabber)
    }
}
