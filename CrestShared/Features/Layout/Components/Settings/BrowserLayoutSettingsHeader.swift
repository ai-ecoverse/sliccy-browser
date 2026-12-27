import SwiftUI

/// The header of the layout editor's settings: what is picked, on a plate, its
/// name, and where it stands, and under them what it is. Anything picked has
/// the way back to the layout's own settings before it, as a settings page
/// has.
struct BrowserLayoutSettingsHeader: View {
    // MARK: - Static Variables

    /// The plate the header's symbol stands on.
    static let plate: CGFloat = 40
    /// The room the symbol of what is true of a piece keeps, so what each says
    /// lines up.
    static let factSymbolWidth: CGFloat = 18
    /// The most lines a title takes, and how far it narrows to fit them.
    private static let mostTitleLines = 3
    private static let leastTitleScale: CGFloat = 0.8

    // MARK: - Variables

    let symbol: String
    let title: LocalizedStringResource
    let detail: Text
    var summary: Text? = nil
    /// Goes back to the layout's own settings, or nil where these are they.
    let back: (() -> Void)?

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.medium) {
            headline
            if let summary {
                summary
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var headline: some View {
        HStack(spacing: CrestSpacing.medium) {
            if let back {
                Button(action: back) {
                    Label("This Layout", systemImage: "chevron.backward")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 15, weight: .semibold))
                }
                .buttonStyle(CrestChromeButtonStyle())
                .help("This Layout")
                .padding(.leading, -CrestSpacing.small)
            }
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .frame(width: Self.plate, height: Self.plate)
                .background {
                    RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
                        .fill(CrestColor.chromeSurface)
                }
            VStack(alignment: .leading, spacing: 2) {
                // A group's name lists its buttons, which one line can't hold.
                Text(title)
                    .font(.title2.weight(.bold))
                    .lineLimit(Self.mostTitleLines)
                    .minimumScaleFactor(Self.leastTitleScale)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                detail
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
