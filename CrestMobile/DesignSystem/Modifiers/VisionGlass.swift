#if os(visionOS)
    import SwiftUI

    // visionOS draws no Liquid Glass: its windows already stand on glass.
    // These stand in for iOS's glass, which the module's own declarations
    // shadow, so a control floating on its own stands on the system's
    // material there, in the same shape and tint, and one that answers the
    // person lights where they look.

    /// The glass a surface takes: none, or the system's material.
    struct Glass: Sendable {
        // MARK: - Static Variables

        static let regular = Glass(isClear: false)
        static let identity = Glass(isClear: true)

        // MARK: - Variables

        fileprivate let isClear: Bool
        fileprivate var tintColor: Color?
        fileprivate var isInteractive = false

        // MARK: - Mutators

        func tint(_ color: Color?) -> Glass {
            var glass = self
            glass.tintColor = color
            return glass
        }

        func interactive(_ isEnabled: Bool = true) -> Glass {
            var glass = self
            glass.isInteractive = isEnabled
            return glass
        }
    }

    /// Controls that share one piece of glass, which visionOS doesn't merge.
    struct GlassEffectContainer<Content: View>: View {
        // MARK: - Variables

        private let content: Content

        // MARK: - Initializers

        init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
            self.content = content()
        }

        // MARK: - Actions - Drawing

        var body: some View { content }
    }

    /// The system's material in `shape` under the content, lit where the
    /// person looks when the glass answers them.
    private struct VisionGlassSurface<SurfaceShape: Shape>: ViewModifier {
        // MARK: - Variables

        let glass: Glass
        let shape: SurfaceShape

        // MARK: - Actions - Drawing

        func body(content: Content) -> some View {
            content
                .background {
                    if !glass.isClear {
                        shape.fill(.regularMaterial)
                            .overlay {
                                if let tint = glass.tintColor { shape.fill(tint) }
                            }
                    }
                }
                .contentShape(.hoverEffect, shape)
                .hoverEffect(isEnabled: glass.isInteractive && !glass.isClear)
        }
    }

    extension View {
        func glassEffect(_ glass: Glass = .regular, in shape: some Shape = Capsule()) -> some View {
            modifier(VisionGlassSurface(glass: glass, shape: shape))
        }
    }
#endif
