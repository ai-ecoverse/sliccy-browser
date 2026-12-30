import SwiftUI

/// A row of Site Controls that runs something or opens a page: a symbol, a
/// title with an optional line under it, and what it shows on its trailing
/// side, such as its value and a chevron.
struct SiteControlsRow<Trailing: View>: View {
    let title: Text
    var symbol: String?
    var subtitle: Text?
    var symbolTint: Color?
    var titleTint: Color?
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Button(action: action) {
            SiteControlsRowLabel(
                title: title, symbol: symbol, subtitle: subtitle, symbolTint: symbolTint, titleTint: titleTint,
                trailing: trailing)
        }
        .buttonStyle(SiteControlsRowButtonStyle())
    }
}

/// A row's button: the design system's hover and press surface over the
/// whole row, reaching past its content on either side so the row's text
/// stays in line with the rest, and no further than the row's own height, so
/// rows stacked together never overlap. Its corners follow the card the row
/// lies in.
struct SiteControlsRowButtonStyle: ButtonStyle {
    @Environment(\.siteControlsMetrics) private var metrics

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, CrestFormRowButtonStyle.reach)
            .contentShape(.rect)
            .crestHoverSurface(cornerRadius: metrics.rowRadius, isPressed: configuration.isPressed)
            .padding(.horizontal, -CrestFormRowButtonStyle.reach)
    }
}

extension SiteControlsRow where Trailing == SiteControlsRowValue {
    /// A row that opens a page, showing `value` before its chevron, or
    /// `compactValue` where `value` does not fit.
    init(
        _ title: LocalizedStringResource, symbol: String, value: String? = nil, compactValue: String? = nil,
        action: @escaping () -> Void
    ) {
        self.init(title: Text(title), symbol: symbol, action: action) {
            SiteControlsRowValue(value: value, compactValue: compactValue, showsChevron: true)
        }
    }
}

/// A row's content, laid out the same whether it is pressed or only read,
/// with room above and below it inside the row for a hover surface. Its
/// symbol and words dim while the row cannot be used; what its trailing side
/// holds, such as its keys or its switch, dims itself.
struct SiteControlsRowLabel<Trailing: View>: View {
    let title: Text
    var symbol: String?
    var subtitle: Text?
    var symbolTint: Color?
    var titleTint: Color?
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.siteControlsMetrics) private var metrics
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let opacity = isEnabled ? 1 : CrestOpacity.disabledGlyph
        HStack(spacing: CrestSpacing.small + 1) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: metrics.glyphSize * 0.9, weight: .regular))
                    .foregroundStyle(symbolTint ?? .secondary)
                    .frame(width: metrics.glyphSize + 4)
                    .opacity(opacity)
            }
            VStack(alignment: .leading, spacing: 1) {
                title
                    .font(metrics.rowFont)
                    .foregroundStyle(titleTint ?? .primary)
                    .lineLimit(1)
                if let subtitle {
                    subtitle
                        .font(metrics.detailFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(opacity)
            trailing()
        }
        .frame(minHeight: metrics.rowHeight - metrics.rowInset * 2)
        .padding(.vertical, metrics.rowInset)
        .contentShape(.rect)
    }
}

/// What a row shows on its trailing side: its value in the secondary color,
/// or a shorter one where it does not fit, then a chevron when it opens a
/// page.
struct SiteControlsRowValue: View {
    let value: String?
    var compactValue: String?
    var showsChevron = false

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        HStack(spacing: CrestSpacing.extraSmall + 2) {
            if let value {
                ViewThatFits(in: .horizontal) {
                    text(value)
                    if let compactValue { text(compactValue) }
                }
            }
            if showsChevron {
                CrestFormDisclosureChevron()
            }
        }
    }

    private func text(_ value: String) -> some View {
        Text(verbatim: value)
            .font(metrics.valueFont)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// A caps label over a group of Site Controls, in line with the text of the
/// card under it, with an optional text button such as Edit on its trailing
/// side, which may stand a little taller.
struct SiteControlsSectionHeader<Trailing: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .crestCapsLabel()
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: CrestSpacing.small)
            trailing()
        }
        .padding(.leading, metrics.cardPadding)
        // A text button's surface reaches past its title, which stays in
        // line with the card's trailing edge of text.
        .padding(.trailing, metrics.cardPadding - SiteControlsTextButtonStyle.reach)
        .frame(minHeight: metrics.sectionHeight)
    }
}

extension SiteControlsSectionHeader where Trailing == EmptyView {
    init(title: LocalizedStringResource) {
        self.init(title: title) { EmptyView() }
    }
}

/// A text button in Crest blue, such as Edit, Manage or Copy Link, with the
/// design system's hover and press surface.
struct SiteControlsTextButtonStyle: ButtonStyle {
    // MARK: - Static Variables

    /// How far the button's surface reaches past its title on either side.
    static let reach: CGFloat = 6

    // MARK: - Variables

    @Environment(\.siteControlsMetrics) private var metrics

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(metrics.textButtonFont)
            .foregroundStyle(CrestBrandTheme.accentText)
            .padding(.horizontal, Self.reach)
            .frame(minHeight: metrics.sectionHeight + 2)
            .contentShape(.rect)
            .crestHoverSurface(cornerRadius: 6, isPressed: configuration.isPressed)
    }
}

/// A switch in Site Controls, tinted Crest blue while it is on.
struct SiteControlsSwitch: View {
    let title: Text
    let isOn: Binding<Bool>

    var body: some View {
        Toggle(isOn: isOn) { title }
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(CrestBrandTheme.accent)
            #if os(macOS)
                .controlSize(.mini)
            #endif
    }
}

/// A group of a page's rows on one card, under an optional caps label, with
/// an optional line under them.
struct SiteControlsPageSection<Content: View>: View {
    var title: LocalizedStringResource?
    var footer: Text?
    @ViewBuilder var content: () -> Content

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.labelSpacing) {
            if let title {
                SiteControlsSectionHeader(title: title)
            }
            SiteControlsRowGroup(content: content)
            if let footer {
                footer
                    .font(metrics.detailFont)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, metrics.cardPadding)
            }
        }
    }
}

/// Rows on one card: each row's hover surface sits just inside the card,
/// its corners following the card's, and its text stands in as far as the
/// text of every other card.
struct SiteControlsRowGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.horizontal, metrics.cardPadding)
        .padding(.vertical, metrics.cardInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .siteControlsCard()
    }
}

extension View {
    /// Lays this on a card of Site Controls: Crest's card fill, in the
    /// corners every card, tile and group of rows shares. The fill is solid
    /// rather than the device's material, which would show the page behind
    /// the popover through the flyout's own surface.
    func siteControlsCard() -> some View {
        modifier(SiteControlsCardModifier())
    }
}

/// The card under a group of Site Controls.
private struct SiteControlsCardModifier: ViewModifier {
    @Environment(\.siteControlsMetrics) private var metrics

    func body(content: Content) -> some View {
        content.background(
            CrestColor.chromeSurface, in: RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous))
    }
}
