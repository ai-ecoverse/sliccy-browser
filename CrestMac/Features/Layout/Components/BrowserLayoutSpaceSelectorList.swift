import SwiftUI

/// The Space Selector's list: every Space to pick from, on the control's own
/// plate (``BrowserLayoutGrownPlate``), whose header is the control's own
/// row. The Spaces list in the Space Manager's order, a primary Space's
/// Sub-Spaces set in under it.
struct BrowserLayoutSpaceSelectorList: View {
    // MARK: - Types

    /// A row of the list: a Space, set in when it is a Sub-Space.
    private struct Row: Identifiable {
        let space: BrowserSpaceIdentity
        let isSubSpace: Bool

        var id: UUID { space.id }
    }

    // MARK: - Static Variables

    static let rowCrestSize: CGFloat = 18
    /// How far a Sub-Space's row stands in under its primary.
    static let subSpaceIndent: CGFloat = 14
    /// How far a row comes from as it settles into place.
    static let settleDistance: CGFloat = 10

    // MARK: - Variables

    let browser: BrowserStore
    let presentation: BrowserLayoutPlatePresentation
    let region: BrowserLayoutListRegion
    let selectSpace: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    private var shown: BrowserSpaceIdentity? {
        browser.shownSpace.map(BrowserSpaceIdentity.init(space:))
    }

    /// The Spaces in the Space Manager's order, each primary's Sub-Spaces
    /// set in under it.
    private var rows: [Row] {
        browser.availableSpaces.map {
            Row(space: BrowserSpaceIdentity(space: $0), isSubSpace: browser.isSubSpace($0))
        }
    }

    // MARK: - Actions - Drawing

    var body: some View {
        let rows = rows
        if let list = try? browser.core.query(OpenSpacesList(facts: region.facts, spaces: rows.count)) {
            BrowserLayoutGrownPlate(presentation: presentation, region: region, list: list.plate, browser: browser) {
                header
            } rows: { showsRows in
                self.list(rows: rows, list: list, showsRows: showsRows)
            }
        }
    }

    /// The control's row: the shown Space and the chevron, where the control
    /// stands.
    private var header: some View {
        Button(action: presentation.close) {
            HStack(spacing: 0) {
                if let shown {
                    HStack(
                        spacing: BrowserLayoutSpaceSelector.nameInset - BrowserLayoutSpaceSelector.crestInset
                            - BrowserLayoutSpaceSelector.crestSize
                    ) {
                        BrowserSpaceSymbolArtwork(
                            identity: shown, size: BrowserLayoutSpaceSelector.crestSize, lockSize: 5)
                        Text(shown.name)
                            .font(CrestTypography.label)
                            .lineLimit(1)
                    }
                    .padding(.leading, BrowserLayoutSpaceSelector.crestInset)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(CrestTypography.compactControlGlyph)
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, BrowserLayoutSpaceSelector.chevronInset)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // It stands over the control, so a press on it is the control's.
        .modifier(
            BrowserLayoutPlatePress(
                presentation: presentation, frame: presentation.controlFrame, form: region.form, select: selectSpace))
    }

    /// Every Space, as `list` stands them, from the shown one.
    private func list(rows: [Row], list: LayoutSpacesListPlacement, showsRows: Bool) -> some View {
        ScrollViewReader { reader in
            VStack(spacing: list.rowGap) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    rowButton(
                        row, order: list.plate.growsUp ? rows.count - 1 - index : index, in: list, showsRows: showsRows)
                }
            }
            .padding(list.inset)
            .onAppear {
                if let id = shown?.id { reader.scrollTo(id, anchor: .center) }
            }
        }
    }

    /// One Space's row, coming in `order` rows from the control, as `list`
    /// stands it. It lights as the pointer is over it, and as a press from
    /// the control is.
    private func rowButton(
        _ row: Row, order: Int, in list: LayoutSpacesListPlacement, showsRows: Bool
    ) -> some View {
        let isSelected = row.id == (presentation.pickedID ?? shown?.id)
        let isTracked = presentation.trackedID == row.id
        return Button {
            presentation.pick(row.id, select: selectSpace)
        } label: {
            HStack(spacing: 10) {
                BrowserSpaceSymbolArtwork(identity: row.space, size: Self.rowCrestSize, lockSize: 5)
                    .frame(width: Self.rowCrestSize, height: Self.rowCrestSize)
                Text(row.space.name)
                    .font(CrestTypography.label)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, (row.isSubSpace ? Self.subSpaceIndent : 0) + 5)
            .frame(height: list.rowHeight)
            .contentShape(Rectangle())
            .crestHoverSurface(cornerRadius: CrestRadius.compact)
            .background {
                if isTracked {
                    RoundedRectangle(cornerRadius: CrestRadius.compact, style: .continuous).fill(CrestColor.hover)
                }
            }
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: CrestRadius.compact, style: .continuous)
                        .fill(CrestColor.selection)
                        .matchedGeometryEffect(id: "selection", in: selection)
                }
            }
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            presentation.rowFrames[row.id] = frame
        }
        .id(row.id)
        .opacity(showsRows ? 1 : 0)
        .offset(y: showsRows || reduceMotion ? 0 : (list.plate.growsUp ? Self.settleDistance : -Self.settleDistance))
        .animation(
            showsRows
                ? (reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.plateRowIn(order + 2))
                : CrestMotion.plateRowsOut,
            value: showsRows
        )
        .animation(CrestMotion.plateSelection.unlessReducingMotion(reduceMotion), value: presentation.pickedID)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
