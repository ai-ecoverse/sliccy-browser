import SwiftUI

/// Minus and plus centered just below the color wheel: minus takes the
/// chosen color out, which pops away while the rest stay, and plus adds one
/// where color theory puts it, which pops in and becomes the chosen one.
struct CrestColorCountControls: View {
    // MARK: - Variables

    @Binding var draft: FillDraft
    @Binding var selection: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        HStack(spacing: CrestColorCountControlsMetrics.spacing) {
            Button("Remove Color", systemImage: "minus", action: remove)
                .disabled(!draft.fill.isGradient)
                .help(Text("Remove Color"))
            Button("Add Color", systemImage: "plus", action: add)
                .disabled(!draft.fill.canAddColor)
                .help(Text("Add Color"))
        }
        .labelStyle(.iconOnly)
        .buttonStyle(CrestChromeButtonStyle(controlSize: CrestColorPopoverMetrics.control, showsRestingFill: true))
    }

    // MARK: - Mutators

    private func add() {
        withAnimation(CrestMotion.colorPop.unlessReducingMotion(reduceMotion)) {
            draft.apply(.addFillColor(AddFillColor()))
            selection = draft.fill.colors.count - 1
        }
    }

    private func remove() {
        guard draft.stops.indices.contains(selection) else { return }
        let index = selection
        withAnimation(CrestMotion.colorPop.unlessReducingMotion(reduceMotion)) {
            draft.apply(.removeFillColor(RemoveFillColor(key: draft.stops[index].key)))
            selection = min(index, draft.fill.colors.count - 1)
        }
    }
}

enum CrestColorCountControlsMetrics {
    static let spacing: CGFloat = 12
}
