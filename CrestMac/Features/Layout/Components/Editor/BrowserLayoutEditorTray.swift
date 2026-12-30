import SwiftUI

/// The layout editor's controls, standing straight on the page's place in
/// the Space's colours: Undo, Redo, the default layout and Done along the
/// top; down the left the presets, each drawn as a small window of the
/// layout it makes, the components in their groups, each a piece as the
/// canvas draws it, and the actions by section, which a search narrows, to
/// drag out onto an edge, click to add, or drag a piece back onto to remove;
/// past a hairline, the column that holds the settings of what is picked.
/// Where the page's place is too narrow for both, a switch turns between the
/// components and the settings.
struct BrowserLayoutEditorTray: View {
    // MARK: - Static Variables

    /// The narrowest a component's tile gets, which shows what a piece of it
    /// holds, and an action's.
    private static let componentWidth: CGFloat = 200
    private static let actionWidth: CGFloat = 96

    /// The most components across, and the most actions.
    private static let mostComponents = 4
    private static let mostActions = 8
    /// The narrowest a preset gets, and how tall it stands for its width,
    /// a window's proportions.
    private static let presetWidth: CGFloat = 120
    private static let presetAspect: CGFloat = 0.625
    /// The room between tiles.
    private static let tileSpacing: CGFloat = 10
    /// How tall the header's row stands, and the room under it.
    private static let headerHeight: CGFloat = 36
    private static let headerGap: CGFloat = 36
    /// The room between the components and the settings column, the
    /// hairline in its middle.
    private static let columnGap: CGFloat = 32
    /// The narrowest the left column gets beside the settings column; any
    /// narrower and the two take turns.
    private static let leastLeft: CGFloat = 434
    /// How far a component's check reaches past its tile's corner.
    static let badgeReach: CGFloat = 6
    /// How tall the fade is where a column scrolls on.
    private static let fade: CGFloat = 16

    // MARK: - Variables

    let model: BrowserRootModel
    let session: BrowserLayoutEditorSession
    /// What the components' pictures draw from.
    let pieces: BrowserLayoutPieceContext
    /// Whether the layout takes a component dragged out onto it.
    let takesChanges: Bool
    /// The room the controls stand in.
    let room: CGSize
    /// How each component stands down a sidebar, which its tile shows.
    let samples: BrowserLayoutComponentSamples

    /// Whether the settings stand in the components' place, where the two
    /// take turns.
    @State private var showsSettings = false

    /// Whether the page's place is too narrow for both columns.
    private var takesTurns: Bool {
        room.width < Self.leastLeft + Self.columnGap + BrowserLayoutEditorSettingsColumn.width
    }

    /// How wide the presets and components stand.
    private var leftWidth: CGFloat {
        takesTurns ? room.width : room.width - Self.columnGap - BrowserLayoutEditorSettingsColumn.width
    }

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(alignment: .leading, spacing: Self.headerGap) {
            header
                .frame(height: Self.headerHeight)
            if session.takesChanges {
                if takesTurns {
                    turns
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        left
                            .frame(width: leftWidth)
                        Rectangle()
                            .fill(CrestColor.subtleBorder)
                            .frame(width: CrestLayout.hairline)
                            .frame(width: Self.columnGap)
                            .padding(.bottom, Self.fade)
                        scrolling { BrowserLayoutEditorSettingsColumn(model: model, session: session) }
                            .frame(width: BrowserLayoutEditorSettingsColumn.width)
                    }
                }
            } else {
                Text(readOnlyCaption)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: room.width, height: room.height, alignment: .topLeading)
        .background { BrowserLayoutEditorTrayWash(session: session) }
        // The brand's blue rather than the Mac's own, as in Settings.
        .tint(CrestBrandTheme.accent)
        // Picking something turns to its settings, as does picking another
        // button of the picked group, and clicking the empty canvas turns back.
        .onChange(of: session.selected) { _, selected in
            showsSettings = selected != nil
        }
        .onChange(of: session.button) { _, button in
            if button != nil { showsSettings = true }
        }
    }

    /// The presets, the components and the actions, scrolling where the
    /// place is short.
    private var left: some View {
        scrolling(isCanvas: true) { catalog }
    }

    /// A switch between the components and the settings, which take turns
    /// in the place under it.
    private var turns: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.extraLarge) {
            Picker("Show", selection: $showsSettings) {
                Text("Components").tag(false)
                Text(selectionTitle).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .fixedSize()
            // The system's control keeps the width its first names gave it, so
            // one is made for each name.
            .id(String(localized: selectionTitle))
            if showsSettings {
                scrolling { BrowserLayoutEditorSettingsColumn(model: model, session: session) }
            } else {
                scrolling(isCanvas: true) { catalog }
            }
        }
    }

    /// The presets, then the components in their groups, then the actions.
    private var catalog: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.extraLarge) {
            section {
                Text("Presets").crestCapsLabel()
            } content: {
                presets
            }
            section {
                // The hint stands beside the title, or under it where the
                // column is narrow.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: CrestSpacing.small) {
                        Text("Components").crestCapsLabel()
                        BrowserLayoutEditorTrayStatus(session: session)
                    }
                    VStack(alignment: .leading, spacing: CrestSpacing.extraSmall) {
                        Text("Components").crestCapsLabel()
                        BrowserLayoutEditorTrayStatus(session: session)
                    }
                }
            } content: {
                components
            }
            BrowserLayoutEditorActions(
                session: session, takesChanges: takesChanges,
                columns: Self.columns(across: leftWidth, least: Self.actionWidth, most: Self.mostActions),
                spacing: Self.tileSpacing)
        }
    }

    /// `content`, scrolling where the place is short and fading where it
    /// goes on. Where it is part of the canvas, a click on its empty room
    /// lets go of what is picked, as one on the rest of the canvas does.
    private func scrolling(isCanvas: Bool = false, @ViewBuilder _ content: () -> some View) -> some View {
        let content = content()
        return GeometryReader { proxy in
            ScrollView(.vertical) {
                content
                    // Room for the checks over the tiles' corners.
                    .padding(Self.badgeReach)
                    .frame(
                        maxWidth: .infinity, minHeight: max(0, proxy.size.height - Self.fade), alignment: .topLeading
                    )
                    .background {
                        if isCanvas { BrowserLayoutEditorEmptyCanvas(session: session) }
                    }
            }
        }
        .contentMargins(.bottom, Self.fade, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.automatic)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
            }
        }
        .padding(-Self.badgeReach)
    }

    /// What the settings are of, in the switch where they take turns: a group
    /// by its kind, as the settings name its buttons, which can run past the
    /// place's width.
    private var selectionTitle: LocalizedStringResource {
        guard let shown = session.shown else { return "This Layout" }
        switch session.selected {
        case .piece(let id):
            guard let piece = BrowserLayoutEdit.place(of: id, in: shown)?.piece else { return "This Layout" }
            return piece.isGroup ? piece.kind.title : piece.title
        case .region(let edge): return edge.seen.title
        case .corner(let corner): return corner.seen.title
        case nil: return "This Layout"
        }
    }

    // MARK: - Actions - Header

    /// The title and the buttons beside it, which shorten where the place is
    /// narrow, and stand alone where it is narrower still, so Done is always
    /// in reach.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                title
                Spacer(minLength: 8)
                buttons(defaultLabel: .titleOnly)
            }
            HStack(spacing: 6) {
                title
                Spacer(minLength: 8)
                buttons(defaultLabel: .iconOnly, pairSpacing: 0)
            }
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                buttons(defaultLabel: .iconOnly, pairSpacing: 0, asksInFull: false)
            }
        }
    }

    private var title: some View {
        Text("Customize Layout")
            .font(.title.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
    }

    /// Undo and Redo, `pairSpacing` apart, the default layout's button
    /// labelled `defaultLabel`, and Done. The question before a reset is
    /// only its buttons unless it `asksInFull`.
    @ViewBuilder
    private func buttons(defaultLabel: some LabelStyle, pairSpacing: CGFloat = 6, asksInFull: Bool = true)
        -> some View
    {
        if session.confirmsReset {
            resetConfirmation(asksInFull: asksInFull)
        } else {
            undoRedo(pairSpacing: pairSpacing)
            defaultLayoutButton.labelStyle(defaultLabel)
        }
        Button("Done") { model.chrome.closeLayoutEditor() }
            .buttonStyle(.crestPrimary)
            .keyboardShortcut(.defaultAction)
            .fixedSize()
    }

    private func undoRedo(pairSpacing: CGFloat) -> some View {
        HStack(spacing: pairSpacing) {
            glyph(.undo, isEnabled: session.canUndo, action: session.undo)
            glyph(.redo, isEnabled: session.canRedo, action: session.redo)
        }
    }

    /// Asks before the layout goes back to the default, in the header's
    /// place, which Undo brings back after.
    private func resetConfirmation(asksInFull: Bool) -> some View {
        HStack(spacing: 6) {
            if asksInFull {
                Text("Replace it with the default layout?")
                    .font(.callout)
                    .lineLimit(1)
                    .fixedSize()
            }
            Button("Cancel") { CrestMotion.perform(.styleChange) { session.confirmsReset = false } }
                .buttonStyle(.crestSecondary)
                .fixedSize()
            Button("Reset") {
                session.reset()
                CrestMotion.perform(.styleChange) { session.confirmsReset = false }
            }
            .buttonStyle(.crestDestructive(tint: CrestColor.danger))
            .fixedSize()
        }
    }

    private var defaultLayoutButton: some View {
        Button {
            CrestMotion.perform(.styleChange) { session.confirmsReset = true }
        } label: {
            Label("Default Layout", systemImage: "arrow.counterclockwise")
        }
        .buttonStyle(.crestSecondary)
        .help(Text("Default Layout"))
        .disabled(!session.canReset || !session.takesChanges)
        .fixedSize()
    }

    /// A button that does here what the system's `keys` do.
    private func glyph(_ keys: FixedShortcut, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        let title = String(localized: keys.title)
        return Button(title, systemImage: keys.symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(CrestChromeButtonStyle())
            .keyboardShortcut(keys.shortcut?.keyboardShortcut)
            .disabled(!isEnabled || !session.takesChanges)
            .commandHelp(nil, fixed: keys, titled: title)
    }

    // MARK: - Actions - Sections

    private func section(
        @ViewBuilder title: () -> some View, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small + 2) {
            title()
            content()
        }
    }

    /// Every preset in even rows across the left column, all in one where
    /// they fit, each a small window, the one the layout matches ringed.
    private var presets: some View {
        let space = model.browser.shownSpace
        let presets = session.presets
        // In even rows, so no preset stands alone under the rest.
        let fit = Self.columns(across: leftWidth, least: Self.presetWidth, most: presets.count)
        let columns = (1...fit).reversed().first { presets.count.isMultiple(of: $0) && 2 * $0 > fit } ?? fit
        let width = Self.width(of: columns, across: leftWidth)
        return Grid(horizontalSpacing: Self.tileSpacing, verticalSpacing: Self.tileSpacing) {
            ForEach(Array(stride(from: 0, to: presets.count, by: columns)), id: \.self) { start in
                GridRow(alignment: .top) {
                    ForEach(presets[start..<min(start + columns, presets.count)], id: \.preset.tag) { offer in
                        BrowserLayoutEditorPresetButton(offer: offer, space: space, height: width * Self.presetAspect) {
                            session.apply(offer.preset)
                        }
                    }
                }
            }
        }
    }

    /// Every component, in its group under the group's name, the groups
    /// side by side across the left column as far as their tiles fit, so
    /// the tiles fill it as the actions do.
    private var components: some View {
        let groups = LayoutPieceGroup.all.map { ($0, $0.members.map { BrowserLayoutPart($0) }) }
        let fit = Self.columns(across: leftWidth, least: Self.componentWidth, most: Self.mostComponents)
        // Whole groups to a row, so no row ends in an empty column.
        let span = min(fit, groups.map(\.1.count).max() ?? 1)
        let columns = max(span, fit - fit % span)
        let width = Self.width(of: columns, across: leftWidth)
        return VStack(alignment: .leading, spacing: CrestSpacing.large) {
            ForEach(Self.rows(of: groups.map(\.1.count), across: columns), id: \.self) { row in
                HStack(alignment: .top, spacing: Self.tileSpacing) {
                    ForEach(row, id: \.self) { index in
                        let (group, parts) = groups[index]
                        VStack(alignment: .leading, spacing: CrestSpacing.small) {
                            Text(group.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            tiles(parts, columns: min(parts.count, columns), width: width)
                        }
                    }
                }
            }
        }
    }

    /// `parts` in rows `columns` across, each tile `width` wide.
    private func tiles(_ parts: [BrowserLayoutPart], columns: Int, width: CGFloat) -> some View {
        let placed = session.shown.map { BrowserLayoutPlan(editing: $0) }
        return Grid(alignment: .topLeading, horizontalSpacing: Self.tileSpacing, verticalSpacing: Self.tileSpacing) {
            ForEach(Array(stride(from: 0, to: parts.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(parts[start..<min(start + columns, parts.count)], id: \.self) { part in
                        BrowserLayoutEditorComponentTile(
                            part: part, isPlaced: placed?.places(part) ?? false, session: session,
                            pieces: pieces, takesChanges: takesChanges, width: width, samples: samples
                        )
                        .equatable()
                    }
                }
            }
        }
    }

    // MARK: - Actions - Reading

    /// How many things at least `least` wide fit across `across` points,
    /// up to `most`.
    private static func columns(across: CGFloat, least: CGFloat, most: Int) -> Int {
        max(1, min(most, Int((across + Self.tileSpacing) / (least + Self.tileSpacing))))
    }

    /// How wide each of `columns` things stands across `across` points.
    private static func width(of columns: Int, across: CGFloat) -> CGFloat {
        max(0, (across - CGFloat(columns - 1) * Self.tileSpacing) / CGFloat(columns))
    }

    /// Groups `counts` things large, by their order, in rows `columns`
    /// across: each row the groups that fit it whole, a group wider than a
    /// row on its own.
    private static func rows(of counts: [Int], across columns: Int) -> [[Int]] {
        var rows: [[Int]] = []
        var used = columns
        for (index, count) in counts.enumerated() {
            let span = min(count, columns)
            if used + span > columns {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(index)
            used += span
        }
        return rows
    }

    private var readOnlyCaption: LocalizedStringResource {
        if session.shown?.isReadOnly == true {
            return "A newer version of Crest arranged this layout, so it can’t be changed here."
        }
        return "This layout can’t be changed any more."
    }
}

extension BrowserLayoutEditorTray: @MainActor Equatable {
    /// The tray is equal to one over the same session, taking changes alike,
    /// as SwiftUI compares a view's inputs: carrying a piece, which redraws
    /// the editor round it for each place it would land, leaves the tray's
    /// presets and pictures alone, and what the tray reads of the session
    /// redraws it when that changes.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.session === rhs.session && lhs.model === rhs.model && lhs.takesChanges == rhs.takesChanges
            && lhs.pieces.plan.primary?.edge == rhs.pieces.plan.primary?.edge && lhs.room == rhs.room
    }
}

/// One preset in the tray: the window it makes, in a window's proportions
/// on the Space's colours, ringed in the accent while the layout matches
/// it, and its name.
private struct BrowserLayoutEditorPresetButton: View {
    // MARK: - Static Variables

    private static let ringWidth: CGFloat = 1.5

    // MARK: - Variables

    let offer: LayoutPresetOffer
    let space: SpaceModel?
    /// How tall the window stands.
    let height: CGFloat
    let apply: () -> Void

    private var isCurrent: Bool { offer.isCurrent }

    private var well: RoundedRectangle {
        RoundedRectangle(cornerRadius: CrestRadius.compact, style: .continuous)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        Button(action: apply) {
            VStack(spacing: 6) {
                BrowserLayoutEditorStillPicture { BrowserLayoutPresetDiagram(layout: offer.layout, space: space) }
                    .padding(3)
                    .frame(height: height)
                    .crestHoverSurface(cornerRadius: CrestRadius.compact)
                    .background { well.fill(CrestColor.chromeSurface) }
                    .overlay {
                        if isCurrent { well.strokeBorder(CrestBrandTheme.accent, lineWidth: Self.ringWidth) }
                    }
                Text(offer.preset.title)
                    .font(.caption.weight(isCurrent ? .semibold : .medium))
                    .foregroundStyle(isCurrent ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(offer.preset.note))
        .accessibilityLabel(Text(offer.preset.title))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// The wash under the editor's controls while a piece of the layout is held
/// over them, which takes the piece out.
private struct BrowserLayoutEditorTrayWash: View {
    /// How far past the controls the wash reaches.
    private static let reach: CGFloat = CrestSpacing.medium

    let session: BrowserLayoutEditorSession

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CrestRadius.panel, style: .continuous)
    }

    var body: some View {
        let isTaking = BrowserLayoutEditorTrayStatus.takesDraggedPiece(in: session)
        ZStack {
            if isTaking {
                shape
                    .fill(CrestColor.hover)
                    .overlay { shape.strokeBorder(CrestColor.selectedBorder, lineWidth: 1.5) }
            }
        }
        .padding(-Self.reach)
        .allowsHitTesting(false)
        .animation(CrestMotion.hover.unlessReducingMotion(reduceMotion), value: isTaking)
    }
}

/// The line beside the components that says what a drag would do, how to
/// start one, or what the core last refused.
private struct BrowserLayoutEditorTrayStatus: View {
    let session: BrowserLayoutEditorSession

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isTaking = Self.takesDraggedPiece(in: session)
        Group {
            if let message = session.message {
                Label(message, systemImage: "info.circle")
            } else if let status = session.status {
                if isTaking {
                    Label("Release to remove \(Text(status.piece.title))", systemImage: "tray.and.arrow.down")
                } else if Self.places(status.piece, in: session) {
                    Label("Drop it here to remove it", systemImage: "tray.and.arrow.down")
                } else {
                    Label("Drop it on an edge, or between pieces", systemImage: "hand.point.up.left")
                }
            } else {
                Text("Drag onto an edge, or back here to remove")
            }
        }
        .font(.caption)
        .foregroundStyle(isTaking ? .primary : .secondary)
        .lineLimit(1)
        .truncationMode(.tail)
        .animation(CrestMotion.collection.unlessReducingMotion(reduceMotion), value: session.message)
    }

    // MARK: - Actions - Reading

    /// Whether a piece of the layout is held over the editor's controls,
    /// which take it out.
    static func takesDraggedPiece(in session: BrowserLayoutEditorSession) -> Bool {
        guard let status = session.status, status.lands(at: .tray) else { return false }
        return places(status.piece, in: session)
    }

    /// Whether the layout the core holds places `piece` itself, or the group
    /// it was lifted out of.
    private static func places(_ piece: LayoutPiece, in session: BrowserLayoutEditorSession) -> Bool {
        guard let shown = session.shown else { return false }
        return ([piece.id] + (piece.actions?.cells ?? []).map(\.id)).contains { BrowserLayoutEdit.holds($0, in: shown) }
    }
}
