import SwiftUI

/// The system material each surface material is drawn with.
private struct SurfaceMaterialDrawing: SurfaceMaterialVisitor {
    func ultraThin() -> Material { .ultraThinMaterial }
    func thin() -> Material { .thinMaterial }
    func regular() -> Material { .regularMaterial }
    func thick() -> Material { .thickMaterial }
    func ultraThick() -> Material { .ultraThickMaterial }
}

extension SurfaceMaterial {
    // MARK: - Variables

    /// What a layer of this material is filled with. Reduce Transparency
    /// renders every one opaque on its own.
    @MainActor var material: Material { visit(with: SurfaceMaterialDrawing()) }

    // MARK: - Actions - Choice

    /// The device's choice, or `override` where a view draws one of its own.
    /// Read where each layer draws it, so changing it never changes a
    /// window's environment.
    @MainActor
    static func shown(_ override: SurfaceMaterial?) -> SurfaceMaterial {
        override ?? BrowserDeviceAppearanceStore.shared.surfaceMaterial
    }
}

extension EnvironmentValues {
    /// A material that replaces the device's choice under it, as a preview
    /// that shows each one sets. Nil draws the device's choice.
    @Entry var crestSurfaceMaterial: SurfaceMaterial? = nil
}
