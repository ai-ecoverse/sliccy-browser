import CoreGraphics

/// The size a page is previewed at, one of the core's CSS viewports, not
/// hardware or user-agent emulation.
struct BrowserDeveloperViewport: Equatable, Sendable {
    // MARK: - Variables

    let preset: DeveloperViewportPreset
    let size: CGSize

    /// Whether the person typed the size in rather than choosing a preset.
    var isCustom: Bool { preset.editsSize }

    // MARK: - Initializers

    /// The preview at `size`, or at the size `preset` names; nil without one.
    init?(_ preset: DeveloperViewportPreset, size: DeveloperViewportSize? = nil) {
        guard let size = size ?? preset.size else { return nil }
        self.preset = preset
        self.size = CGSize(width: size.width, height: size.height)
    }
}

/// Preserve the CSS layout size while fitting its presentation into the Space.
/// Preview uses 100% content zoom; only its presentation scales down.
struct BrowserDeveloperViewportLayout {
    let contentSize: CGSize
    let scale: CGFloat

    init(viewport: BrowserDeveloperViewport?, available: CGSize) {
        guard let viewport else {
            contentSize = available
            scale = 1
            return
        }
        contentSize = viewport.size
        scale = max(0, min(1, available.width / contentSize.width, available.height / contentSize.height))
    }
}
