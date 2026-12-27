import SwiftUI

/// The address field or the Site Controls as the layout editor draws them:
/// still, holding no page and none of its requests, so the editor never
/// becomes a second place a site's prompt opens from.
struct BrowserLayoutFieldStandIn: View {
    // MARK: - Static Variables

    /// How far the field stands in from its plate.
    private static let inset: CGFloat = 4

    // MARK: - Variables

    let part: BrowserLayoutPart
    let form: BrowserLayoutPieceForm

    /// Whether the piece is the address field, which stands as the field
    /// it opens the palette from.
    private var isAddressField: Bool {
        BrowserLayoutRole(part.kind.role) == .addressField
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if isAddressField, !form.isRail {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    Text("Search or enter website")
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    CrestSurfaceLayer(shape: RoundedRectangle(cornerRadius: CrestRadius.compact, style: .continuous))
                }
                // The field stands evenly inside its plate.
                .padding(Self.inset)
            } else {
                Image(systemName: isAddressField ? "magnifyingglass" : part.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(part.title))
    }
}
