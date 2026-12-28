import SwiftUI

/// The head of a Split View's or a group's card: its icon and its name, or
/// the field that renames it, laid out as a tab's card lays out its own.
struct BrowserTabCardHead<Icon: View, Field: View>: View {
    // MARK: - Variables

    let title: String
    let titleSizeStep: CGFloat
    /// What VoiceOver reads after the name, such as how many tabs there are.
    let spokenValue: Text
    let isShown: Bool
    let isRenaming: Bool
    /// What a tap does, or nil for a picture of a card, which answers nothing.
    let open: (() -> Void)?
    /// What a tap on the icon does where the rest of the card picks it, such
    /// as opening a group, or nil where the icon does as the card does.
    var openIcon: (() -> Void)?
    /// The circle at the head's end while the sidebar picks.
    var pickButton: BrowserTabPickButton?
    @ViewBuilder let icon: Icon
    @ViewBuilder let field: Field

    @Environment(\.browserInteractionCapabilities) private var capabilities

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if isRenaming {
                content { field }
            } else if let open {
                Button(action: open) {
                    content { name }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(spokenValue)
                .accessibilityAddTraits(isShown ? .isSelected : [])
            } else {
                content { name }
            }
        }
        .overlay(alignment: .leading) {
            if let openIcon {
                Button(action: openIcon) {
                    Color.clear.frame(width: controlSize.width).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(title)")
            }
        }
        .overlay(alignment: .trailing) { pickButton }
        .modifier(
            BrowserSidebarDensityFont(
                scale: BrowserDeviceAppearanceStore.shared.tabSize, supportsTouch: capabilities.supportsTouch,
                sizeStep: titleSizeStep, weight: .semibold)
        )
    }

    private var controlSize: CGSize { capabilities.trailingControlMetrics.controlSize }

    private var name: some View {
        Text(title).lineLimit(1)
    }

    private func content(@ViewBuilder _ label: () -> some View) -> some View {
        HStack(spacing: CrestSpacing.small) {
            icon
            label()
            Spacer(minLength: 0)
        }
        .padding(.leading, BrowserTabCard.headLeadingInset)
        .padding(.trailing, pickButton == nil ? BrowserTabCard.headLeadingInset : controlSize.width)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// Marks the card a shown tab lies in as the place its page zooms out of: a
/// Split View's card for the tab in front, and a group's for the shown tab
/// inside it. A card carries one such mark at most.
struct BrowserTabCardPromotion: ViewModifier {
    /// The shown tab the card holds, or nil while it holds none.
    let shownTab: TabStateModel?
    let context: BrowserSidebarListContext

    func body(content: Content) -> some View {
        let source = shownTab.flatMap { $0.isStartPage ? nil : $0 }
        content.modifier(
            BrowserPlatformTabPromotionSourceModifier(
                id: source.map { BrowserTabPromotionID.value(for: $0.id) } ?? "",
                namespace: source.flatMap { context.promotionNamespace(for: $0.placement) },
                usesNativeNavigationTransition: context.capabilities.usesNativeNavigationTransition,
                isEnabled: source != nil))
    }
}

/// Gives a Split View's or a group's card its menu, with the whole card above
/// it where a finger holds it, so a pile never lends the menu a cut strip.
/// What the preview draws reads the window's pictures too, which a menu's
/// preview is drawn apart from.
struct BrowserTabCardMenu<MenuItems: View, Preview: View>: ViewModifier {
    // MARK: - Variables

    let card: BrowserTabCard
    let context: BrowserSidebarListContext
    @ViewBuilder let menuItems: () -> MenuItems
    /// The card to show above the menu, whole.
    @ViewBuilder let preview: (BrowserTabCard) -> Preview

    @Environment(\.browserTabPictures) private var pictures
    @Environment(\.sidebarSpacePresentation) private var spacePresentation
    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        if context.capabilities.supportsOrganization {
            content.contextMenu {
                // While the sidebar picks, a hold only lifts the card.
                if !context.isPicking { menuItems() }
            } preview: {
                preview(card.whole)
                    .frame(width: card.width)
                    .environment(\.browserInteractionCapabilities, context.capabilities)
                    .environment(\.browserTabPictures, pictures)
                    .environment(\.sidebarSpacePresentation, spacePresentation)
                    .environment(\.colorScheme, colorScheme)
            }
        } else {
            content
        }
    }
}
