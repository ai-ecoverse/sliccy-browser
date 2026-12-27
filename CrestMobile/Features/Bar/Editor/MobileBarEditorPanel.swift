import SwiftUI

/// The editor's own piece of glass beside the bar: Undo and Redo, the edge the
/// bar stands at, the bars to start from, and what the bar leaves out.
struct MobileBarEditorPanel: View {
    // MARK: - Static Variables

    private static let cornerRadius: CGFloat = 30
    private static let headerHeight: CGFloat = 54
    private static let sideRoom: CGFloat = 10

    // MARK: - Variables

    let bar: MobileBarModel
    let edge: BarEdge
    /// Whether the bar belongs to a narrow window rather than to a phone.
    let isWindow: Bool

    /// The room between the panel's sides.
    @State private var width: CGFloat = 0

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: CrestSpacing.large) {
                MobileBarPresetRow(bar: bar)
                MobileBarTray(bar: bar, width: width)
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: {
                width = $0
            }
            .padding(.horizontal, Self.sideRoom)
            .padding(.top, CrestSpacing.extraExtraSmall)
            .padding(.bottom, CrestSpacing.large)
        }
        // The names have a fixed room each, so they grow only so far.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity)
        .contentShape(.rect(cornerRadius: Self.cornerRadius, style: .continuous))
        // Glass that bends under a finger would sway with every piece.
        .glassEffect(.regular, in: .rect(cornerRadius: Self.cornerRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bar-editor")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Button("Undo", systemImage: "arrow.uturn.backward", action: bar.undo)
                .disabled(!bar.history.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward", action: bar.redo)
                .disabled(!bar.history.canRedo)
            Spacer()
            edgeButton
            Button("Done", action: bar.editing.end)
                .buttonStyle(.crestPrimary)
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
                .padding(.horizontal, CrestSpacing.extraSmall)
        }
        .labelStyle(.iconOnly)
        .font(CrestTypography.touchControlGlyph)
        .buttonStyle(CrestGlassButtonStyle(diameter: CrestLayout.minimumHitTarget, wearsGlass: false))
        .padding(.horizontal, CrestSpacing.small)
        .frame(height: Self.headerHeight)
        .background {
            Text(isWindow ? "Narrow Window" : "Customize")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var edgeButton: some View {
        let move = MobileBarMoves.toOtherEdge(from: edge)
        return Button(move.title, systemImage: move.symbol) {
            if let edit = move.edit { bar.change(edit) }
        }
    }
}
