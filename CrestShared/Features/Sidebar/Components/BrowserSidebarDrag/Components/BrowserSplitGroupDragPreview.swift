import SwiftUI

/// What a lifted split group looks like under the finger: the grouped container
/// with its count affordance and one line per member, so the run reads as the
/// single block it moves as, or its members side by side past its chevron where
/// the split shows as one row.
///
/// Scoped rather than left to the system's own snapshot, for the reason the tab
/// and folder previews are: a sidebar row is inset inside its own bounds, and
/// the default lift plate is the full row rectangle — wider than the surface it
/// is meant to be lifting, with the plate's own background showing around it.
struct BrowserSplitGroupDragPreview: View {
    let members: [TabStateModel]
    let favicons: FaviconAssets
    let profileID: UUID
    var rowWidth = BrowserTabDragPreviewLayout.rowSize.width
    var sourceHeight: CGFloat?
    var loadedTabIDs: Set<UUID>?
    /// Whether the split shows as one row, which its preview then does too.
    var showsOneRow = false

    private static let containerPadding = BrowserSidebarMetrics.containerPadding
    private static let lineSpacing: CGFloat = CrestSpacing.extraExtraSmall
    private static let headerHeight: CGFloat = 20
    private static let headerGlyphSize: CGFloat = 11
    /// Compact next to the row's own 44pt touch targets: the preview stands for
    /// the run, and a full-height stack of four would fill the sidebar.
    private static let memberLineHeight: CGFloat = 28
    private static let chevronLane = BrowserSidebarSplitGroupRowMetrics.touch.chevronLane

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)

        Group {
            if showsOneRow {
                oneRow
            } else {
                VStack(spacing: Self.lineSpacing) {
                    header
                    lines
                }
            }
        }
        .padding(Self.containerPadding)
        .frame(width: width)
        .background { CrestSurfaceLayer(shape: shape) }
        .overlay {
            shape.strokeBorder(CrestColor.subtleBorder, lineWidth: 0.5)
        }
        .crestElevation(.dragged)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Split View with \(members.count) tabs")
        .modifier(SurfaceToneAppearance())
    }

    /// The members side by side, past the lane the chevron stands in.
    private var oneRow: some View {
        BrowserSidebarSplitGroupSections(leadingIndent: 0) { lines }
            .padding(.leading, Self.chevronLane)
            .overlay(alignment: .leading) {
                BrowserSidebarSplitGroupChevron(isListed: false, glyphSize: Self.headerGlyphSize)
                    .frame(width: Self.chevronLane)
            }
    }

    private var lines: some View {
        ForEach(members, id: \.id) { member in
            line(for: member)
        }
    }

    private var header: some View {
        HStack(spacing: CrestSpacing.extraSmall) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: Self.headerGlyphSize, weight: .semibold))
            Text(members.count, format: .number)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .frame(height: Self.headerHeight)
    }

    private func line(for member: TabStateModel) -> some View {
        HStack(spacing: CrestSpacing.small) {
            TabStateFaviconView(tab: member, favicons: favicons, profileID: profileID, size: 18)
                .frame(width: 20)
            Text(member.shownTitle)
                .lineLimit(1)
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, CrestSpacing.small)
        .frame(height: lineHeight)
        .browserTabResidency(isLoaded: loadedTabIDs?.contains(member.id) ?? true)
        .allowsHitTesting(false)
    }

    // MARK: - Actions - Layout

    /// One row keeps the width its split has, which a touch sidebar can make
    /// wider than any width a pointer one takes.
    private var width: CGFloat {
        showsOneRow
            ? max(rowWidth, BrowserTabDragPreviewLayout.rowSize.width)
            : BrowserTabDragPreviewLayout.resolvedRowWidth(rowWidth)
    }

    /// Each member's height: its share of the split's own, once the header and
    /// the gaps over the members are off it.
    private var lineHeight: CGFloat {
        guard let sourceHeight else { return Self.memberLineHeight }
        let height = sourceHeight - Self.containerPadding * 2
        if showsOneRow { return max(Self.memberLineHeight, height) }
        return max(
            Self.memberLineHeight,
            (height - Self.headerHeight - Self.lineSpacing * CGFloat(members.count)) / CGFloat(max(members.count, 1)))
    }
}
