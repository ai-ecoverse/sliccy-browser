import SwiftUI

/// A run of a layout's buttons that takes its shape as one: a bar, a corner,
/// a rail or a sidebar's row. It leaves out the buttons set to hide while
/// what they do can't run (``BrowserLayoutHiddenButtons``), which each piece
/// in it reads. In the editor every button stays.
struct BrowserLayoutButtonRun: ViewModifier {
    // MARK: - Variables

    /// The pieces in the run, or nil where they are part of a larger one.
    let pieces: [LayoutPiece]?
    let context: BrowserLayoutPieceContext

    @State private var hidden = BrowserLayoutHiddenButtons()
    @FocusState private var holdsFocus: Bool

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let hiding = context.isInEditor ? [] : (pieces ?? []).flatMap(\.hidingButtons)
        content
            .transformEnvironment(\.browserLayoutHiddenButtons) { if pieces != nil { $0 = hidden } }
            .background {
                if !hiding.isEmpty {
                    BrowserLayoutButtonWatch(hiding: hiding, context: context, hidden: hidden)
                        .accessibilityHidden(true)
                }
            }
            .focused($holdsFocus)
            .onChange(of: holdsFocus) { _, holdsFocus in hidden.holdsFocus = holdsFocus }
    }
}

/// Follows which of a run's hiding buttons can run, and the pointer over the
/// run. It stands apart from the run, so a page's changes draw only it again.
private struct BrowserLayoutButtonWatch: View {
    // MARK: - Types

    private struct Attention: NSViewRepresentable {
        let hidden: BrowserLayoutHiddenButtons

        func makeNSView(context: Context) -> BrowserLayoutAttentionView {
            BrowserLayoutAttentionView()
        }

        func updateNSView(_ view: BrowserLayoutAttentionView, context: Context) {
            view.run = hidden
            hidden.attention = view
        }
    }

    // MARK: - Variables

    let hiding: [LayoutPiece.HidingButton]
    let context: BrowserLayoutPieceContext
    let hidden: BrowserLayoutHiddenButtons

    @Environment(\.browserWindowCommands) private var windowCommands
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The buttons that would leave the run now, or nil while nothing tells:
    /// the layout editor covers the window, where no command but its own
    /// runs.
    private var leaving: Set<UUID>? {
        guard let actions = windowCommands?.actions, context.model.chrome.layoutEditor == nil else { return nil }
        return Set(
            hiding.filter { BrowserLayoutCommandAction.waits($0.command, in: context, for: actions) }.map(\.id))
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Attention(hidden: hidden)
            .onChange(of: leaving, initial: true) { _, leaving in
                guard let leaving else { return }
                hidden.animation = CrestMotion.dragSource.unlessReducingMotion(reduceMotion)
                hidden.leaveOut(leaving)
            }
    }
}
