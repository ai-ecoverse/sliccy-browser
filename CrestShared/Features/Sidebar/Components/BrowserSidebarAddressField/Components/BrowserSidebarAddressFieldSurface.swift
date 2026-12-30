import SwiftUI

/// The address field's own surface: the band it occupies, the tint that fills
/// from the leading edge as a page loads, and the ring that says it is being
/// edited.
///
/// It is a modifier rather than a container because the sidebar field is not
/// its only wearer — the Quick Window dresses its own address row in the same
/// surface without adopting the sidebar's anatomy.
struct BrowserSidebarAddressFieldSurface: ViewModifier {
    // MARK: - Variables

    var metrics = BrowserSidebarAddressFieldMetrics.pointer
    var leadingPadding: CGFloat? = nil
    let progress: Double
    /// Optional live progress reader evaluated inside a dedicated leaf view so
    /// high-frequency load progress ticks do not rebuild the address bar.
    var progressProvider: (@MainActor () -> Double)? = nil
    let isLoading: Bool
    let isEditing: Bool
    /// The accent of the Space the field belongs to.
    var ownAccent: BrandColor? = nil
    /// What a click on the surface means where nothing inside the field takes
    /// it, such as the band above and below a one-line address. Nil leaves
    /// the surface inert, as a picture of the field is.
    var activate: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Environment(\.spaceChromeAccent) private var spaceAccent
    @Environment(\.browserAddressEdit) private var addressEdit
    @Environment(\.browserAddressFieldDrawsSurface) private var drawsSurface

    private var appearance: AddressAppearanceModel { BrowserDeviceAppearanceStore.shared.address }
    private var accent: Color {
        appearance.color?.color ?? spaceAccent ?? (ownAccent ?? SpaceBranding.fallbackColor).color
    }

    private var editingInPlace: Bool { isEditing && addressEdit != nil }

    private var fieldShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)
    }

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        band(
            content
                .padding(.leading, leadingPadding ?? metrics.horizontalPadding)
                .padding(.trailing, metrics.horizontalPadding)
        )
        .background {
            if drawsSurface {
                activating(layers)
                    .opacity(editingInPlace ? 0 : 1)
                if let addressEdit {
                    let joined = editingInPlace && addressEdit.showsResults && !addressEdit.isCollapsing
                    BrowserAddressEditSurface(extensionBelow: joined ? addressEdit.resultsHeight : 0, accent: accent)
                        .opacity(editingInPlace ? 1 : 0)
                        .allowsHitTesting(false)
                }
            }
        }
        .overlay {
            fieldShape
                .strokeBorder(
                    isEditing
                        ? (appearance.usesAccentWhenEditing ? accent : metrics.editingRingColor)
                        : accent.opacity(AppearanceNumber.addressBorder.bounded(appearance.border)),
                    lineWidth: appearance.border > 0 || appearance.usesAccentWhenEditing
                        ? max(1, metrics.editingRingWidth) : metrics.editingRingWidth,
                    antialiased: true
                )
                // The ring is drawn over the field's edge; a click there is
                // the surface's.
                .allowsHitTesting(false)
                .opacity(drawsSurface && !editingInPlace ? 1 : 0)
        }
    }

    /// The material, the tint and the loading fill under the field's contents.
    private var layers: some View {
        ZStack(alignment: .leading) {
            CrestSurfaceLayer(shape: fieldShape)
            if !reduceTransparency {
                fieldShape.fill(accent.opacity(AppearanceNumber.addressFill.bounded(appearance.fill) * 0.4))
            }
            BrowserAddressFieldLoadingFill(
                shape: fieldShape,
                accent: accent,
                progress: progress,
                progressProvider: progressProvider,
                isLoading: isLoading,
                reduceMotion: reduceMotion
            )
        }
    }

    /// The layers under the field, taking the clicks its contents leave to
    /// the surface. The contents stand in front, so a control inside the
    /// field still takes its own.
    @ViewBuilder
    private func activating(_ layers: some View) -> some View {
        if let activate {
            layers
                .contentShape(fieldShape)
                .onTapGesture(perform: activate)
                .accessibilityHidden(true)
        } else {
            layers
        }
    }

    @ViewBuilder
    private func band(_ content: some View) -> some View {
        if metrics.growsWithContent {
            content.frame(minHeight: metrics.height)
        } else {
            content.frame(height: metrics.height)
        }
    }
}

/// Isolates high-frequency `estimatedProgress` updates into a single-shape
/// leaf so the address bar and its accessory controls stay idle while a page
/// loads.
private struct BrowserAddressFieldLoadingFill: View {
    let shape: RoundedRectangle
    let accent: Color
    let progress: Double
    let progressProvider: (@MainActor () -> Double)?
    let isLoading: Bool
    let reduceMotion: Bool

    private var loadingProgress: CGFloat {
        let value = progressProvider?() ?? progress
        return BrowserPageSurfacePresentation.loadingProgress(
            estimatedProgress: value,
            isNavigating: isLoading
        )
    }

    var body: some View {
        let currentProgress = loadingProgress
        shape
            .fill(accent.opacity(isLoading ? BrowserSidebarAddressFieldMetrics.loadingFillOpacity : 0))
            .scaleEffect(x: currentProgress, anchor: .leading)
            .mask(shape)
            .animation(
                CrestMotion.loadingProgress.unlessReducingMotion(reduceMotion),
                value: currentProgress
            )
    }
}

extension View {
    func browserAddressFieldSurface(
        metrics: BrowserSidebarAddressFieldMetrics = .pointer,
        leadingPadding: CGFloat? = nil,
        progress: Double,
        progressProvider: (@MainActor () -> Double)? = nil,
        isLoading: Bool,
        isEditing: Bool,
        ownAccent: BrandColor? = nil,
        activate: (() -> Void)? = nil
    ) -> some View {
        modifier(
            BrowserSidebarAddressFieldSurface(
                metrics: metrics,
                leadingPadding: leadingPadding,
                progress: progress,
                progressProvider: progressProvider,
                isLoading: isLoading,
                isEditing: isEditing,
                ownAccent: ownAccent,
                activate: activate
            )
        )
    }
}
