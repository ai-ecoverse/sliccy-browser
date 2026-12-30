import SwiftUI

extension View {
    /// Draws the window's text in the color each view's scheme asks for on
    /// visionOS, from the window's root down. Elsewhere the system does.
    func mobileWindowInk() -> some View {
        #if os(visionOS)
            foregroundStyle(VisionInk())
        #else
            self
        #endif
    }

    /// Keeps the toolbar visionOS hangs under the window in the system's own
    /// ink. It takes its items' environment from the sidebar, which reads as
    /// its Space does, but stands on glass away from the Space's colors.
    func mobileOrnamentInk() -> some View {
        #if os(visionOS)
            environment(\.colorScheme, .dark)
        #else
            self
        #endif
    }
}

#if os(visionOS)
    // A visionOS window stands on glass, and tells its content so through
    // `backgroundMaterial`. While that is set, SwiftUI draws its label colors,
    // the default text color among them, in vibrant white whatever scheme they
    // are given, so a Space whose colors ask for dark text never got it. Its
    // materials stay dark in a light scheme as well. These stand in for
    // SwiftUI's modifiers, which the module's own declarations shadow,
    // wherever a view is given a scheme or a material. A dark scheme draws as
    // the system does.

    extension EnvironmentValues {
        /// The glass the window stands on, kept while a light scheme hides it.
        @Entry fileprivate var windowGlass: Material? = nil
    }

    extension View {
        func environment(
            _ keyPath: WritableKeyPath<EnvironmentValues, ColorScheme>, _ scheme: ColorScheme
        ) -> some View {
            modifier(VisionColorScheme(keyPath: keyPath, scheme: scheme))
        }
    }

    extension Shape {
        func fill(_ material: Material) -> some View {
            VisionMaterialFill(shape: self, material: material)
        }
    }

    /// Gives the content a scheme, and lets a light one's ink show by hiding
    /// the window's glass from it.
    private struct VisionColorScheme: ViewModifier {
        // MARK: - Variables

        let keyPath: WritableKeyPath<EnvironmentValues, ColorScheme>
        let scheme: ColorScheme

        @Environment(\.backgroundMaterial) private var material
        @Environment(\.windowGlass) private var windowGlass

        // MARK: - Actions - Drawing

        func body(content: Content) -> some View {
            let glass = material ?? windowGlass
            content
                .transformEnvironment(keyPath) { $0 = scheme }
                .environment(\.windowGlass, glass)
                .environment(\.backgroundMaterial, scheme == .light ? nil : glass)
        }
    }

    /// The label color as an explicit style, which a menu's label also takes.
    /// The system hosts that label apart, and its own label color there is
    /// white in either scheme.
    private struct VisionInk: ShapeStyle {
        func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
            environment.colorScheme == .light ? AnyShapeStyle(Color.black) : AnyShapeStyle(Color.primary)
        }
    }

    /// The system's material in `shape`, lit in a light scheme so that dark
    /// text reads on it.
    private struct VisionMaterialFill<FillShape: Shape>: View {
        // MARK: - Static Variables

        /// How much white lies over the material in a light scheme.
        private static var light: Double { 0.5 }

        // MARK: - Variables

        let shape: FillShape
        let material: Material

        @Environment(\.colorScheme) private var colorScheme

        // MARK: - Actions - Drawing

        var body: some View {
            shape.fill(AnyShapeStyle(material))
                .overlay { shape.fill(Color.white.opacity(colorScheme == .light ? Self.light : 0)) }
        }
    }
#endif
