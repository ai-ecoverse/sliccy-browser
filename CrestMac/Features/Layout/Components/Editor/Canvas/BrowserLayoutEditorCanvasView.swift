import SwiftUI

/// Hands the layout editor's pieces to the AppKit canvas that draws and moves
/// them, with what each piece draws from and the environment SwiftUI gives
/// the editor.
struct BrowserLayoutEditorCanvasView: NSViewRepresentable {
    // MARK: - Variables

    let session: BrowserLayoutEditorSession
    /// What the pieces draw from, outside the editor's own editing.
    let pieces: BrowserLayoutPieceContext
    /// The layout every window wears, which moves the pieces when it
    /// changes.
    let layout: DeviceLayout?
    /// Where any layout stands in the editor, which the canvas asks of each
    /// draft it draws.
    let measure: BrowserLayoutEditorCanvas.Measuring
    /// The piece picked, and the button picked in it where it is a group.
    let selection: UUID?
    let button: UUID?
    let takesChanges: Bool
    /// How each component stands down a sidebar, which a piece carried
    /// there or nowhere shows.
    let samples: BrowserLayoutComponentSamples
    /// The corners the person chose, which the plates take as they change.
    let corners: Double
    /// Whether a bar's or a side's edge follows the pointer.
    var followsEdge = false

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> BrowserLayoutEditorCanvas {
        BrowserLayoutEditorCanvas(session: session)
    }

    func updateNSView(_ canvas: BrowserLayoutEditorCanvas, context: Context) {
        let environment = context.environment
        let scene = BrowserLayoutEditorCanvas.Scene(
            measure: measure, selection: selection, button: button, takesChanges: takesChanges, samples: samples,
            reduceMotion: environment.accessibilityReduceMotion, direction: environment.layoutDirection,
            followsEdge: followsEdge)
        let (pieces, session) = (pieces, session)
        let painter = BrowserLayoutEditorCanvas.Painter(
            piece: { drawing, plan in
                BrowserLayoutEditorPieceContent(
                    piece: drawing.piece, isMember: drawing.isMember, form: drawing.form, line: drawing.line,
                    lines: drawing.lines, band: drawing.band, laidOut: drawing.laidOut, carried: drawing.carried,
                    context: pieces.planned(plan), session: session, environment: environment)
            },
            badge: { BrowserLayoutEditorRemoveBadge() },
            caption: { BrowserLayoutEditorProblemCaption(message: $0, environment: environment) },
            tooltip: { piece in
                let command = environment.commandKeysActHere && !piece.isGroup ? piece.part.command : nil
                let view = CrestTooltipAnchorView(
                    tooltip: CrestTooltip(
                        title: String(localized: piece.title), reason: nil,
                        caps: command.flatMap { environment.browserShortcuts?.keyCaps(for: $0) } ?? []),
                    locale: environment.locale)
                if let command, let commands = environment.browserWindowCommands {
                    view.keysRun = { commands.keysRun(command) }
                }
                return view
            },
            isDark: environment.colorScheme == .dark, ink: environment.spaceChromeForeground ?? .primary)
        canvas.update(scene, painter: painter)
    }
}
