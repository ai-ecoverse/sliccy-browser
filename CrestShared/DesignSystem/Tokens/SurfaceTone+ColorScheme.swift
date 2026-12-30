import SwiftUI

/// The scheme a surface of each tone draws in over content in `scheme`, in a
/// window that reads in `window`, or in `scheme` itself when no window scheme
/// is known.
private struct SurfaceToneScheme: SurfaceToneVisitor {
    let scheme: ColorScheme
    let window: ColorScheme?

    func automatic() -> ColorScheme { scheme }
    func light() -> ColorScheme { .light }
    func dark() -> ColorScheme { .dark }
    func system() -> ColorScheme { window ?? scheme }
}

extension SurfaceTone {
    // MARK: - Actions - Scheme

    /// The scheme a surface draws in over content in `scheme`, by the
    /// material color this device chose.
    @MainActor
    static func shownScheme(over scheme: ColorScheme, window: ColorScheme?) -> ColorScheme {
        BrowserDeviceAppearanceStore.shared.surfaceTone.visit(with: SurfaceToneScheme(scheme: scheme, window: window))
    }
}
