#if os(visionOS)
    import SwiftUI

    // visionOS has no UIKit gesture representable. This stands in for the iPad's
    // `MobileLayoutCarry` there under its name, so the editor hands it to
    // `gesture` unchanged and a pinch carries what a finger does.

    /// A pinch that carries something: from where it began, wherever it goes,
    /// until it lets go. The scroll view it may lie in waits for it, and a tap
    /// stays a tap. Points are the window's, as the system reports them.
    struct MobileLayoutCarry: ViewModifier {
        // MARK: - Static Variables

        private static let minimumDistance: CGFloat = 10

        // MARK: - Variables

        /// The pinch moved far enough to carry what lies where it began.
        let lift: (CGPoint) -> Void
        let move: (CGPoint) -> Void
        let drop: () -> Void
        /// The system took the pinch away.
        let cancel: () -> Void

        /// Whether a pinch is under way, which the system takes back however it
        /// ends.
        @GestureState private var isPinching = false
        @State private var isCarrying = false

        // MARK: - Actions - Recognizing

        func body(content: Content) -> some View {
            content
                .highPriorityGesture(
                    DragGesture(minimumDistance: Self.minimumDistance, coordinateSpace: .global)
                        .updating($isPinching) { _, isPinching, _ in isPinching = true }
                        .onChanged { value in
                            if !isCarrying {
                                isCarrying = true
                                lift(value.startLocation)
                            }
                            move(value.location)
                        }
                        .onEnded { _ in
                            isCarrying = false
                            drop()
                        }
                )
                .onChange(of: isPinching) { _, isPinching in
                    guard !isPinching, isCarrying else { return }
                    isCarrying = false
                    cancel()
                }
        }
    }

    extension View {
        func gesture(_ carry: MobileLayoutCarry) -> some View { modifier(carry) }
    }
#endif
