import SwiftUI

/// The Space Switcher piece across a side's row or a bar: the Spaces in a
/// well that fits them, in the middle of the piece, as the sidebar's own
/// switcher holds them, in as many rows as the core's Space Switcher stands
/// them down a wide side.
///
/// Fit, the default, keeps each Space at its usual size until the well runs
/// out, then narrows them all together, as far as the core's fit allows;
/// the well keeps its height. Past that, or at a size the person fixed,
/// arrows come in at the well's ends and its track scrolls, keeping the
/// shown Space in view.
struct BrowserLayoutSpaceWell: View {
    // MARK: - Variables

    let browser: BrowserStore
    let metrics: BrowserSpacePickerMetrics
    let selectSpace: (UUID) -> Void
    /// The Space Switcher piece the well draws, and how it stands there.
    let piece: LayoutPiece
    let form: LayoutForm

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let appearance = BrowserDeviceAppearanceStore.shared

    private var spaces: [BrowserSpaceIdentity] {
        browser.availableSpaces.map(BrowserSpaceIdentity.init(space:))
    }

    /// The well's style before it fits its Spaces: dots packed together, and
    /// either way keeping its height as its Spaces narrow.
    private var baseStyle: CrestSpaceIconPickerStyle {
        (appearance.shownSpaceIcons.showsDots ? CrestSpaceIconPickerStyle.compact.dotted() : .compact).keepingHeight()
    }

    /// What the core fits the Spaces by: the style's segment and padding, and
    /// the person's sizing and scale.
    private var facts: LayoutSpaceWellFacts {
        LayoutSpaceWellFacts(
            segmentWidth: Double(baseStyle.minimumSegmentWidth), trackPadding: Double(baseStyle.trackPadding),
            sizing: appearance.spaceIconSizing, chosenScale: appearance.spaceIconScale)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        // The rows and the largest scale don't depend on the width.
        let standing = fit(width: 0)
        let height = baseStyle.scaled(by: CGFloat(standing.largestScale)).inRows(standing.rows).trackHeight
        GeometryReader { geometry in
            let width = geometry.size.width
            let fit = fit(width: Double(width))
            let scale = CGFloat(fit.scale)
            let style = baseStyle.scaled(by: scale).inRows(fit.rows)
            BrowserSpaceSwitcherCompactPicker(
                spaces: spaces,
                selectedSpaceID: browser.selectedSpaceID,
                reorderState: sidebarInteraction.sidebarReorderState,
                metrics: metrics.scaled(by: scale),
                selectSpace: selectSpace,
                allocation: BrowserSpaceSwitcherCompactAllocation(
                    pickerViewportWidth: width, pickerContentWidth: style.contentWidth(spaceCount: fit.perRow),
                    overflowButtonWidth: style.overflowButtonWidth),
                style: style,
                sidebarLook: browser.availableSpaces.first { $0.id == browser.selectedSpaceID }?.shown
            )
            .frame(width: width, height: geometry.size.height)
        }
        .frame(height: height)
        // Icons and dots cross-fade, and the Spaces ease to their new size.
        .animation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion), value: appearance.shownSpaceIcons)
        .animation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion), value: appearance.spaceIconSizing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Spaces")
    }

    /// How the core's Space Switcher stands the Spaces in a well `width`
    /// wide, or in one row at their usual size where the core can't say.
    private func fit(width: Double) -> LayoutSpaceWellFit {
        (try? browser.core.query(
            FitSpaceWell(piece: piece, form: form, spaces: browser.availableSpaces.count, width: width, facts: facts)))
            ?? LayoutSpaceWellFit(rows: 1, perRow: max(1, browser.availableSpaces.count), scale: 1, largestScale: 1)
    }
}
