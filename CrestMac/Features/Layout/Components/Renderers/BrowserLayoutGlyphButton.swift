import SwiftUI

/// A piece's button drawn as its glyph in the plate it fills, or held in the
/// address field as the field's own buttons draw.
struct BrowserLayoutGlyphButton: View {
    // MARK: - Variables

    let title: String
    /// The command the button runs, whose keys its tooltip shows.
    let command: BrowserCommand?
    let symbol: String
    /// The slot the button stands in, whose form and plate it draws in.
    let slot: BrowserLayoutComponentSlot
    /// Whether what the button opens stands open.
    var isSelected = false
    let action: () -> Void

    // MARK: - Actions - Presentation

    var body: some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            // Held in the field, as the field's own buttons draw.
            .font(
                slot.form.isHeld
                    ? .system(size: BrowserTabTrailingControlMetrics.pointer.glyphSize, weight: .medium) : nil
            )
            .foregroundStyle(slot.form.isHeld ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .buttonStyle(
                CrestReachingButtonStyle(
                    style: CrestChromeButtonStyle(
                        controlSize: slot.plate, isSelected: isSelected, pressReach: slot.pressReach()))
            )
            .commandHelp(command, titled: title)
    }
}
