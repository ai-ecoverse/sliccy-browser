import SwiftUI

/// Shared icon buttons and selection for desktop and touch Space pickers, over
/// Spaces of the read model's identities or draft values.
struct CrestSpaceIconPicker<Space: BrowserSpaceIdentifying, SegmentContent: View>: View {
    // MARK: - Variables

    let spaces: [Space]
    let selectedSpaceID: UUID?
    let selectSpace: (UUID) -> Void
    var style: CrestSpaceIconPickerStyle = .compact
    var accessibilityIdentifier: String?
    var selectionPresentation: SpacePagerPresentation? = nil
    var segmentSize = CGSize(
        width: CrestSpaceIconPickerMetrics.segmentWidth,
        height: CrestSpaceIconPickerMetrics.segmentHeight)
    /// Whether the picker draws its track, the selection and the outline
    /// around a group. Dots go without them and show both by their shade.
    var drawsSurfaces = true
    @ViewBuilder let segmentContent: (Space) -> SegmentContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var tone: CrestSpaceIconPickerTone { .over(colorScheme) }

    // MARK: - Actions - Drawing

    var body: some View {
        // In rows, each but the last full, a padding apart; the selection
        // goes across and down at once.
        let perRow = style.perRow(of: spaces.count)
        VStack(alignment: .leading, spacing: style.trackPadding) {
            ForEach(Array(stride(from: 0, to: spaces.count, by: perRow)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(spaces[start..<min(start + perRow, spaces.count)]) { space in
                        spaceButton(space)
                    }
                }
            }
        }
        .padding(style.trackPadding)
        .backgroundPreferenceValue(CrestSpaceIconFramePreference.self) { anchors in
            if let selectionPresentation {
                GeometryReader { geometry in
                    PlatformSpacePickerPresentation(
                        presentation: selectionPresentation,
                        style: style,
                        spaces: spaces.map(\.identity),
                        selectedSpaceID: selectedSpaceID,
                        frames: anchors.mapValues { geometry[$0] },
                        drawsHighlight: drawsSurfaces
                    )
                }
            }
        }
        .background {
            CrestSpaceIconPickerShape(style: style)
                .fill(drawsSurfaces ? tone.wellColor : .clear)
        }
        .fixedSize(horizontal: true, vertical: false)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: spaces.map(\.id))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Space")
        .crestAccessibilityIdentifier(accessibilityIdentifier)
    }

    private func spaceButton(_ space: Space) -> some View {
        let identity = space.identity
        let isSelected = space.id == selectedSpaceID
        let accessibilityValue = accessibilityValue(
            isSelected: isSelected,
            requiresAuthentication: identity.requiresAuthentication
        )

        return Button {
            selectSpace(space.id)
        } label: {
            segmentContent(space)
                .frame(
                    width: segmentSize.width,
                    height: segmentSize.height
                )
                .contentShape(.rect)
                .background {
                    if isSelected && selectionPresentation == nil && drawsSurfaces {
                        CrestSpaceIconPickerShape(style: style)
                            .fill(tone.selectorColor)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: identity.name))
        .accessibilityValue(Text(accessibilityValue))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .commandHelp(numberedSelection(of: space), titled: identity.name)
        .id(space.id)
        .anchorPreference(key: CrestSpaceIconFramePreference.self, value: .bounds) { anchor in
            selectionPresentation == nil ? [:] : [space.id: anchor]
        }
    }

    /// The command that shows `space` by its number, as the core counts the
    /// window's Spaces in their order; nil past the last number.
    private func numberedSelection(of space: Space) -> BrowserCommand? {
        spaces.firstIndex { $0.id == space.id }.flatMap { .selecting(.space, number: $0 + 1) }
    }

    private func accessibilityValue(
        isSelected: Bool,
        requiresAuthentication: Bool
    ) -> LocalizedStringResource {
        switch (isSelected, requiresAuthentication) {
        case (true, true):
            "Selected, Private Space"
        case (true, false):
            "Selected, Open Space"
        case (false, true):
            "Private Space"
        case (false, false):
            "Open Space"
        }
    }
}

/// These anchors change with icon layout, not with native scroll or page motion.
private struct CrestSpaceIconFramePreference: PreferenceKey {
    static var defaultValue: [UUID: Anchor<CGRect>] { [:] }

    static func reduce(
        value: inout [UUID: Anchor<CGRect>],
        nextValue: () -> [UUID: Anchor<CGRect>]
    ) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
