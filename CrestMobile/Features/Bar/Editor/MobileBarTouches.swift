import SwiftUI

/// The touches the bar's editor takes, for the whole of the bar and what it
/// leaves out: a drag carries the piece it starts on, and a tap goes to what
/// is under it.
struct MobileBarTouches: ViewModifier {
    // MARK: - Static Variables

    /// How far a finger goes before it carries a piece.
    private static let dragDistance: CGFloat = 6

    // MARK: - Variables

    let bar: MobileBarModel
    let stage: MobileBarStage?

    @Environment(\.layoutDirection) private var layoutDirection
    @GestureState private var isDragging = false

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .gesture(drag.exclusively(before: tap))
            .onChange(of: isDragging) { _, isDragging in
                // A drag the system cancelled never ends.
                if !isDragging { bar.editing.putBack() }
            }
    }

    // MARK: - Actions - Following

    private var drag: some Gesture {
        DragGesture(minimumDistance: Self.dragDistance, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                guard let stage else { return }
                bar.editing.carry(from: value.startLocation, by: value.translation, on: bar, stage: stage)
            }
            .onEnded { _ in bar.editing.drop(on: bar) }
    }

    private var tap: some Gesture {
        SpatialTapGesture(coordinateSpace: .global)
            .onEnded {
                // The column is laid out from the left whichever way the
                // language reads, so the stage says which way that is.
                bar.editing.tap(
                    at: $0.location, on: bar, layoutDirection: stage?.layoutDirection ?? layoutDirection)
            }
    }
}
