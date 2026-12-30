import SwiftUI

/// The editor stays in the bar. Only the rows and the outside-click surface
/// belong to the overlay, which leaves the actual field open to the pointer.
struct BrowserAddressResults: View {
    // MARK: - Variables

    let edit: BrowserAddressEdit
    let model: BrowserCommandPaletteModel
    let field: CGRect

    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        GeometryReader { proxy in
            let showsResults = edit.showsResults
            let bottomOffset = edit.isCollapsing ? -edit.resultsHeight : 0
            let height = max(0, proxy.size.height - BrowserCommandPaletteMetrics.fieldRegionMargin - field.maxY)
            let animation = BrowserCommandSurfaceMorph.commandPaletteAnimation(reduceMotion: reduceMotion)
            ZStack(alignment: .topLeading) {
                BrowserPlatformCommandPaletteDismissLayer(dismiss: { edit.dismiss(model) }, leave: model.dismiss)
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    if showsResults && height > 0 {
                        BrowserCommandPaletteCard(
                            model: model, presentation: .droppingFromBar,
                            maximumResultAreaHeight: min(height, BrowserCommandPaletteLayout.maximumResultAreaHeight),
                            morphNamespace: nil, restingWidth: field.width, queryIsFocused: $focused, showsField: false
                        )
                        // The list keeps the field's width, so a narrow one
                        // leaves the keys' room to the names.
                        .environment(
                            \.browserCommandPaletteShowsKeys,
                            field.width >= CGFloat(DesignLayout.paletteInlineWidth.points)
                        )
                        .opacity(edit.isCollapsing ? 0 : 1)
                        .transition(.identity)
                    }
                }
                .frame(width: field.width, alignment: .top)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { height in
                    if edit.model === model { edit.resultsHeight = height }
                }
                // Only the outline and its clipping edge move. The rows keep
                // their full layout height, including the current scroll offset.
                .mask {
                    RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)
                        .padding(.top, -2 * BrowserSidebarMetrics.layerCornerRadius())
                        .offset(y: bottomOffset)
                }
                .background {
                    BrowserAddressEditSurface(joinsAbove: true)
                        .offset(y: bottomOffset)
                }
                .clipped()
                .mask {
                    Rectangle().scaleEffect(x: 1, y: showsResults ? 1 : 0, anchor: .top)
                }
                .allowsHitTesting(showsResults && !edit.isCollapsing)
                .frame(height: height, alignment: .top)
                .clipped()
                .animation(animation, value: showsResults)
                .offset(x: direction == .leftToRight ? field.minX : field.maxX - proxy.size.width, y: field.maxY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .contentShape(
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addRect(field)
                }, eoFill: true)
        }
        .onAppear { edit.begin(model, reduceMotion: reduceMotion) }
        .onDisappear { edit.end(model) }
    }
}
