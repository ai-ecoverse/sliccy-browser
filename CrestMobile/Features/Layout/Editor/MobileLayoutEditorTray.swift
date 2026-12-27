import SwiftUI

/// The card that stands where the page was while its window is being arranged:
/// the starting layouts, the pieces the layout can still take, and what the
/// picked one is.
struct MobileLayoutEditorTray: View {
    // MARK: - Static Variables

    private static let inset: CGFloat = 18
    private static let headerHeight: CGFloat = 48
    /// How wide a tile gets.
    private static let tiles: ClosedRange<CGFloat> = 84...108

    /// How wide the picked piece's settings stand beside the pieces, and the
    /// least the card is wide to have room for both.
    private static let settingsWidth: CGFloat = 320
    private static let leastBeside: CGFloat = 620

    // MARK: - Variables

    let model: MobileWindowLayoutModel
    let ground: MobileLayoutGround
    let appearance: DeviceAppearance
    let space: SpaceModel?

    private var session: MobileLayoutEditorSession { model.editing }
    private var picked: MobileLayoutMap.Place? { session.carried == nil ? session.picked : nil }
    private var standsBeside: Bool { ground.tray.width >= Self.leastBeside }

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(alignment: .top, spacing: 0) {
                if picked == nil || standsBeside {
                    pieces.transition(.opacity)
                }
                if let picked {
                    settings(of: picked)
                        .frame(width: standsBeside ? Self.settingsWidth : nil)
                        .overlay(alignment: .leading) {
                            if standsBeside { CrestBrandTheme.line.frame(width: CrestLayout.hairline) }
                        }
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(CrestBrandTheme.surface)
        .clipShape(.rect(cornerRadius: CrestRadius.card, style: .continuous))
        .crestElevation(.panel)
        .modifier(BrowserLayoutGroupPictureLiftLayer())
        // The names have a fixed room each, so they grow only so far.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .foregroundStyle(CrestBrandTheme.textDisplay)
        .environment(\.spaceChromeForeground, nil)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { session.end() }
    }

    private var pieces: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CrestSpacing.extraLarge) {
                MobileLayoutPresetRow(
                    model: model, appearance: appearance, space: space, window: ground.size,
                    columnAcross: ground.columnRunsAcross ? ground.placement.column?.edge : nil)
                LazyVGrid(
                    columns: [
                        GridItem(
                            .adaptive(minimum: Self.tiles.lowerBound, maximum: Self.tiles.upperBound),
                            spacing: CrestSpacing.small, alignment: .top)
                    ],
                    spacing: CrestSpacing.large
                ) {
                    ForEach(model.tray, id: \.self) { piece in
                        MobileLayoutEditorTile(piece: piece, session: session, ground: ground)
                            .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
                    }
                }
            }
            .padding(.horizontal, Self.inset)
            .padding(.vertical, CrestSpacing.medium)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func settings(of place: MobileLayoutMap.Place) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CrestSpacing.extraLarge) {
                BrowserLayoutPieceSettings(piece: place.piece, holder: place.edge.seen.title, session: session) {
                    MobileLayoutPieceLooks(place: place, model: model, appearance: appearance)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.inset)
            .padding(.vertical, CrestSpacing.medium)
        }
        .scrollBounceBehavior(.basedOnSize)
        .environment(
            \.browserInteractionCapabilities, BrowserInteractionCapabilities(supportsHover: false, supportsTouch: true)
        )
        .id(place.piece.id)
    }

    private var header: some View {
        let history = model.history
        return HStack(spacing: CrestSpacing.extraSmall) {
            MobileLayoutEditorTitle()
            Spacer(minLength: CrestSpacing.small)
            if let sidebar = ground.placement.sidebar {
                let action: BrowserSidebarToggleAction = session.hidesSidebar ? .show : .hide
                Button(
                    String(localized: action.title),
                    systemImage: sidebar.edge == .trailing ? "sidebar.right" : "sidebar.left",
                    action: session.toggleSidebar)
            }
            Button("Undo", systemImage: "arrow.uturn.backward") {
                CrestMotion.perform(.dragReorder) { model.undo() }
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!history.canUndo)
            Button("Redo", systemImage: "arrow.uturn.forward") {
                CrestMotion.perform(.dragReorder) { model.redo() }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(!history.canRedo)
            Button("Done") { session.end() }
                .buttonStyle(.crestPrimary)
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
                .padding(.leading, CrestSpacing.small)
        }
        .labelStyle(.iconOnly)
        .font(CrestTypography.touchControlGlyph)
        .buttonStyle(CrestGlassButtonStyle(diameter: CrestLayout.minimumHitTarget, wearsGlass: false))
        .padding(.leading, Self.inset)
        .padding(.trailing, CrestSpacing.medium)
        .frame(height: Self.headerHeight)
        .padding(.top, CrestSpacing.small)
    }
}
