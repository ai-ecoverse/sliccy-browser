import SwiftUI

/// The Extensions button: a button's cell with the puzzle piece, which opens
/// the list of every extension the shown Space has
/// (``BrowserLayoutExtensionsList``), and stays lit while it stands open.
struct BrowserLayoutExtensionsButton: View {
    // MARK: - Variables

    let context: BrowserLayoutPieceContext
    let form: BrowserLayoutPieceForm
    /// The plate the button fills.
    let plate: CGSize
    /// How far past it the button's presses reach.
    let pressReach: EdgeInsets

    /// Where the button stands in the window, which its list grows out of.
    @State private var frame = CGRect.zero

    private var presentation: BrowserLayoutPlatePresentation { context.extensionsList }

    // MARK: - Actions - Presentation

    var body: some View {
        let command = BrowserCommand.listExtensions
        Button(String(localized: command.title), systemImage: command.symbol) {
            presentation.toggle(from: frame, form: form)
        }
        .labelStyle(.iconOnly)
        .font(form.isHeld ? .system(size: BrowserTabTrailingControlMetrics.pointer.glyphSize, weight: .medium) : nil)
        .foregroundStyle(form.isHeld ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        .buttonStyle(
            CrestReachingButtonStyle(
                style: CrestChromeButtonStyle(
                    controlSize: plate, isSelected: presentation.phase.isListed, pressReach: pressReach))
        )
        .commandHelp(command)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            self.frame = frame
            // The list opens from the shown page's button alone.
            guard !context.isBeside else { return }
            if presentation.controlFrame.size == frame.size { presentation.controlMoved(to: frame) }
        }
    }
}
