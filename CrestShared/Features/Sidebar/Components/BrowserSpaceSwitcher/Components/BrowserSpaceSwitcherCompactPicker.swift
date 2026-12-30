import SwiftUI

/// A stable-height scroll lane as wide as its room, fading at an end that
/// Spaces lie hidden past.
struct BrowserSpaceSwitcherCompactPicker: View {
    // MARK: - Variables

    let spaces: [BrowserSpaceIdentity]
    let selectedSpaceID: UUID
    var reorderState: BrowserSidebarReorderState? = nil
    let metrics: BrowserSpacePickerMetrics
    let selectSpace: (UUID) -> Void
    /// How wide the lane is.
    let width: CGFloat
    /// The picker's style, before its corners take the tabs' radius.
    var style: CrestSpaceIconPickerStyle = .compact
    /// The selected Space's look as the sidebar the picker lies on draws it,
    /// or nil where it draws the Space's own.
    var sidebarLook: PaintedLook? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.self) private var environment
    @Environment(\.spacePagerPresentation) private var spacePagerPresentation
    @Environment(\.spacePickerStandsOverList) private var standsOverList
    private let appearance = BrowserDeviceAppearanceStore.shared
    /// How far the lane fades at each end, as SwiftUI last heard.
    @State private var scrolledOverflow = BrowserSpacePickerOverflow()
    @State private var lane = SpacePickerLane()
    @State private var viewport = CGRect.zero

    /// How far the lane fades at each end.
    private var overflow: BrowserSpacePickerOverflow { lane.overflow ?? scrolledOverflow }

    /// The picker's style with corners as round as the tabs' and pins'.
    private var shapedStyle: CrestSpaceIconPickerStyle {
        style.rounded(CGFloat(appearance.cornerRadius))
    }

    // MARK: - Actions - Drawing

    var body: some View {
        ScrollViewReader { reader in
            track
                .task(id: selectedSpaceID) {
                    await Task.yield()
                    revealSelection(reader, animated: true)
                }
                .onChange(of: width) {
                    revealSelection(reader, animated: false)
                }
                .onChange(of: spaces.map(\.id)) {
                    revealSelection(reader, animated: false)
                }
        }
        .accessibilitySortPriority(BrowserSpaceSwitcherLayout.pickerAccessibilityPriority)
    }

    private var track: some View {
        let style = shapedStyle
        let showsDots = appearance.shownSpaceIcons.showsDots
        let dots =
            showsDots
            ? BrowserSpaceDot.Field(
                profiles: Dictionary(spaces.map { ($0.id, $0.profileID) }, uniquingKeysWith: { first, _ in first }),
                selectedSpaceID: selectedSpaceID) : nil
        let overrides = showsDots ? [:] : symbolColors(tracksSelection: spacePagerPresentation != nil)
        return ScrollView(.horizontal) {
            CrestSpaceIconPicker(
                spaces: spaces,
                selectedSpaceID: selectedSpaceID,
                selectSpace: selectSpace,
                style: style,
                accessibilityIdentifier: "space-switcher-picker",
                selectionPresentation: spacePagerPresentation,
                segmentSize: CGSize(width: segmentWidth, height: style.segmentHeight),
                drawsSurfaces: !showsDots
            ) { space in
                if let reorderState {
                    BrowserSpacePickerSegment(
                        space: space, reorderState: reorderState, metrics: metrics,
                        visibleRegion: viewport.isEmpty ? nil : viewport, dots: dots,
                        symbolColor: overrides[space.id]
                    )
                } else {
                    BrowserSpacePickerIcon(space: space, metrics: metrics, dots: dots, symbolColor: overrides[space.id])
                }
            }
            .frame(minWidth: width, alignment: .center)
        }
        .environment(\.spacePickerLane, lane)
        // `.hidden` still reserves a legacy scrollbar on macOS.
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .frame(width: width, height: style.trackHeight)
        .mask { endFades }
        .clipShape(CrestSpaceIconPickerShape(style: style))
        .background {
            if standsOverList {
                CrestSpaceIconPickerShape(style: style).fill(.ultraThinMaterial)
            }
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            viewport = $0
        }
        .onScrollGeometryChange(for: BrowserSpacePickerOverflow.self) { geometry in
            BrowserSpacePickerOverflow(
                visibleRect: geometry.visibleRect,
                contentWidth: geometry.contentSize.width
            )
        } action: { _, value in
            scrolledOverflow = value
        }
    }

    private func symbolColors(tracksSelection: Bool) -> [UUID: BrandColor] {
        guard let selectedIndex = spaces.firstIndex(where: { $0.id == selectedSpaceID }) else { return [:] }
        let selected = spaces[selectedIndex]
        var windowEnvironment = environment
        windowEnvironment.colorScheme = environment.deviceColorScheme ?? environment.colorScheme
        let paint = sidebarLook?.paint ?? selected.paint
        let sidebar = BrowserSpaceBannerBackground.colorSamples(of: paint, environment: windowEnvironment)
        let wellTone = CrestSpaceIconPickerTone.over(environment.colorScheme)
        let selectorTone =
            tracksSelection
            ? CrestSpaceIconPickerTone.over(selected.paint.colorScheme(over: windowEnvironment.colorScheme)) : wellTone
        let outline = SpacePickerGroupOutline(profileIDs: spaces.map(\.profileID))
        let primary = outline.primary(of: selectedIndex)
        let groupTone: CrestSpaceIconPickerTone? =
            tracksSelection && outline.outlinesGroups && outline.isGrouped(selectedIndex)
            ? .over(spaces[primary].paint.colorScheme(over: windowEnvironment.colorScheme)) : nil

        let foreground = paint.tone(over: windowEnvironment.colorScheme)
        return Dictionary(
            uniqueKeysWithValues: spaces.enumerated().compactMap { index, space in
                let group = outline.primary(of: index) == primary ? groupTone : nil
                guard
                    let color = wellTone.symbolOverride(
                        for: space, over: sidebar, groupTone: group,
                        selectorTone: index == selectedIndex ? selectorTone : nil,
                        foreground: foreground)
                else { return nil }
                return (space.id, color)
            })
    }

    /// Fades the track out at an end that Spaces lie hidden past, and shows
    /// all of it otherwise. A gradient runs from left to right whichever way
    /// the Spaces do.
    private var endFades: some View {
        let runsLeftToRight = layoutDirection == .leftToRight
        let left = runsLeftToRight ? overflow.previousFade : overflow.nextFade
        let right = runsLeftToRight ? overflow.nextFade : overflow.previousFade
        let length = max(1, width)
        return LinearGradient(
            stops: [
                .init(color: .black.opacity(left > 0 ? 0 : 1), location: 0),
                .init(color: .black, location: min(0.5, left / length)),
                .init(color: .black, location: 1 - min(0.5, right / length)),
                .init(color: .black.opacity(right > 0 ? 0 : 1), location: 1),
            ], startPoint: UnitPoint(x: 0, y: 0.5), endPoint: UnitPoint(x: 1, y: 0.5)
        )
        .environment(\.layoutDirection, .leftToRight)
        .animation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion), value: overflow)
    }

    private var segmentWidth: CGFloat {
        guard style.fillsSegments, !spaces.isEmpty else { return style.minimumSegmentWidth }
        return max(
            style.minimumSegmentWidth,
            (width - 2 * style.trackPadding) / CGFloat(style.perRow(of: spaces.count)))
    }

    private var scrollAnimation: Animation? {
        CrestMotion.scrollAlignment.unlessReducingMotion(reduceMotion)
    }

    private func revealSelection(_ reader: ScrollViewProxy, animated: Bool) {
        // The native leaf follows the pager's tracking and release timeline.
        // A second scrollTo animation would lag that handoff.
        guard spacePagerPresentation == nil,
            let target = BrowserSpaceSwitcherLayout.compactScrollTarget(
                spaceIDs: spaces.map(\.id),
                selectedSpaceID: selectedSpaceID
            )
        else { return }
        withAnimation(animated ? scrollAnimation : nil) {
            reader.scrollTo(target, anchor: .center)
        }
    }
}

extension EnvironmentValues {
    /// Whether a Space picker stands over tabs that scroll on beneath it, so
    /// its track blurs them.
    @Entry var spacePickerStandsOverList: Bool = false
}
