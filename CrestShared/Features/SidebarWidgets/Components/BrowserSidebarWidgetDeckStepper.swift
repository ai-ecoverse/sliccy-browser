import SwiftUI

struct BrowserSidebarWidgetDeckStepper: View {
    let deck: SidebarWidgetDeck
    let select: (String) -> Void
    let cycle: (BrowserSidebarWidgetCarouselDirection) -> Void
    /// Keeps the dots beside a deck too short for all of them, where the arrow
    /// stepper would stand out past it.
    var keepsPageIndicator = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if keepsPageIndicator {
                fullPageIndicator
            } else {
                ViewThatFits(in: .vertical) {
                    fullPageIndicator
                    compactStepper
                }
            }
        }
        .frame(width: BrowserSidebarWidgetDeckStyle.sideStepperRailWidth)
        .focusable(interactions: .activate)
        .focused($isFocused)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            switch press.key {
            case .leftArrow, .upArrow:
                cycle(.previous)
            case .rightArrow, .downArrow:
                cycle(.next)
            default:
                return .ignored
            }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose sidebar widget")
        .accessibilityValue(selectionValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                cycle(.next)
            case .decrement:
                cycle(.previous)
            @unknown default:
                break
            }
        }
    }

    @ViewBuilder private var fullPageIndicator: some View {
        #if os(iOS) || os(visionOS)
            BrowserSidebarWidgetVerticalPageControl(
                numberOfPages: deck.cards.count,
                currentPage: selectedIndex,
                selectPage: selectPage
            )
        #else
            indicatorColumn
        #endif
    }

    private var indicatorColumn: some View {
        VStack(spacing: 0) {
            ForEach(deck.cards) { card in
                indicator(for: card)
            }
        }
        .animation(selectionAnimation, value: deck.selectedID)
    }

    private func indicator(
        for card: SidebarWidgetCard
    ) -> some View {
        let isSelected = card.id == deck.selectedID
        let indicatorSize = BrowserSidebarWidgetDeckStyle.indicatorSize(
            isSelected: isSelected
        )
        return Button {
            select(card.id)
        } label: {
            Circle()
                .fill(
                    isSelected
                        ? Color.primary.opacity(
                            BrowserSidebarWidgetDeckStyle.indicatorActiveOpacity
                        )
                        : Color.secondary.opacity(
                            BrowserSidebarWidgetDeckStyle.indicatorInactiveOpacity
                        )
                )
                .frame(
                    width: indicatorSize.width,
                    height: indicatorSize.height
                )
                .frame(
                    minWidth: BrowserSidebarWidgetDeckStyle.indicatorHitWidth,
                    minHeight: BrowserSidebarWidgetDeckStyle.indicatorDotHitHeight
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(indicatorLabel(for: card))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var selectedIndex: Int {
        deck.cards.firstIndex { $0.id == deck.selectedID } ?? 0
    }

    private func selectPage(_ index: Int) {
        guard deck.cards.indices.contains(index) else { return }
        select(deck.cards[index].id)
    }

    private var compactStepper: some View {
        VStack(spacing: 0) {
            stepButton(.previous, symbol: "chevron.up")
            Text(verbatim: compactSelectionValue)
                .font(CrestTypography.compactMetadata.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, CrestSpacing.extraExtraSmall)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .background(.quaternary, in: .capsule)
            stepButton(.next, symbol: "chevron.down")
        }
    }

    private var selectionValue: String {
        guard let selectedIndex = deck.cards.firstIndex(where: { $0.id == deck.selectedID }) else {
            return "\(deck.cards.count) widgets"
        }
        return "\(selectedIndex + 1) of \(deck.cards.count)"
    }

    private var compactSelectionValue: String {
        guard let selectedIndex = deck.cards.firstIndex(where: { $0.id == deck.selectedID }) else {
            return "\(deck.cards.count)"
        }
        return "\(selectedIndex + 1)/\(deck.cards.count)"
    }

    private var selectionAnimation: Animation? {
        CrestMotion.selection.unlessReducingMotion(reduceMotion)
    }

    /// The deck wraps, so a step control is never a dead end.
    private func stepButton(
        _ direction: BrowserSidebarWidgetCarouselDirection,
        symbol: String
    ) -> some View {
        Button {
            cycle(direction)
        } label: {
            Image(systemName: symbol)
                .frame(
                    minWidth: BrowserSidebarWidgetDeckStyle.indicatorHitWidth,
                    minHeight: BrowserSidebarWidgetDeckStyle.indicatorHitHeight
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(direction.accessibilityLabel)
        )
    }

    private func indicatorLabel(
        for card: SidebarWidgetCard
    ) -> String {
        let position =
            deck.cards.firstIndex(where: { $0.id == card.id })
            .map { $0 + 1 } ?? 1
        return "Widget \(position), \(card.description)"
    }
}
