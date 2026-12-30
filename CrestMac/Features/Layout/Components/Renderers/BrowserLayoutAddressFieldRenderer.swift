import SwiftUI

/// The address field: the page's address, which pages with a Space swipe and
/// opens the command palette in place, and in the Library's side the
/// Library's search while it is open. Down a rail it is a button that opens
/// the field. The editor draws a picture of it, or down a rail what stands in
/// for it.
struct BrowserLayoutAddressFieldRenderer: BrowserLayoutComponentRenderer {
    // MARK: - Variables

    let slot: BrowserLayoutComponentSlot

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.browserLayoutEdge) private var edge

    private var topField: Bool { edge == .top && !context.isBeside && !form.isInSide }

    private var model: BrowserRootModel { slot.context.model }
    private var context: BrowserLayoutPieceContext { slot.context }
    private var piece: LayoutPiece { slot.piece }
    private var kind: LayoutPieceKind { slot.piece.kind }
    private var form: BrowserLayoutPieceForm { slot.form }

    // MARK: - Actions - Presentation

    var body: some View {
        if context.isInEditor, !form.isRail {
            BrowserLayoutAddressPicture(context: context, piece: piece)
        } else if context.isInEditor {
            BrowserLayoutFieldStandIn(part: piece.part, form: form)
        } else {
            addressField
                .modifier(BrowserLayoutLockedPiece(isLocked: context.isSpaceLocked))
        }
    }

    @ViewBuilder private var addressField: some View {
        if let space = context.space {
            if form.isRail {
                BrowserLayoutGlyphButton(
                    title: String(localized: kind.title), command: .openLocation, symbol: kind.symbol, slot: slot
                ) {
                    model.chrome.openLocation(model.address)
                }
            } else if form.isInSide {
                // In the Library's side, the field turns into the Library's
                // search while it is open, as the sidebar's field does.
                ZStack {
                    if let surface = context.sidebar.utilityPresentation.surface,
                        context.plan.turnsIntoLibrarySearch(piece)
                    {
                        librarySearch(surface, in: space)
                            .transition(.opacity)
                    } else {
                        pagedAddress
                            .transition(.opacity)
                    }
                }
                .animation(
                    CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion),
                    value: context.sidebar.utilityPresentation.surface != nil)
            } else {
                pagedAddress
                    .modifier(BrowserLayoutFieldPlacing(place: context.isBeside ? nil : model.chrome.addressFieldPlace))
            }
        }
    }

    /// The field as a Space swipe pages it: the field stays, and each Space
    /// the swipe has in view draws its address and buttons in it, sliding
    /// through as the swipe goes, so the address the swipe leaves slides out
    /// and the arriving one slides in behind it. On a Space's page it shows
    /// that Space's.
    @ViewBuilder private var pagedAddress: some View {
        if let space = model.browser.shownSpace {
            let swipe = context.swipe
            GeometryReader { proxy in
                // The field keeps the shown Space's ink as its contents slide.
                BrowserLayoutSpacePages(
                    browser: model.browser, space: context.space, swipe: swipe, inks: false, step: proxy.size.width
                ) { shown, current in
                    addressBand(space, showing: shown)
                        .environment(\.browserAddressEdit, current && topField ? model.chrome.addressEdit : nil)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .environment(\.browserAddressFieldDrawsSurface, false)
            .modifier(
                BrowserLayoutSpacePageEnds(
                    travel: swipe?.travel ?? 0, softens: swipe?.sample != nil && !reduceMotion)
            )
            .background { addressSurface(context.space ?? space) }
        }
    }

    /// The field's surface under the contents a swipe pages, which stays as
    /// they slide: the shown page loading across it, its ring while the
    /// field is edited, and a click on it opening the field. None of that is
    /// the field's on a page beside the shown one.
    private func addressSurface(_ space: SpaceModel) -> some View {
        let page = context.isBeside ? nil : model.pages.activePage
        let handoff = model.commandPaletteHandoff(reduceMotion: reduceMotion)
        let editing = topField && model.editsTopAddress
        return Color.clear
            .browserAddressFieldSurface(
                metrics: BrowserInteractionCapabilities().addressFieldMetrics,
                progress: 0,
                progressProvider: { page?.estimatedProgress ?? 0 },
                isLoading: page?.live.isLoading == true,
                isEditing: editing || !context.isBeside && model.isAddressEditingBinding.wrappedValue,
                ownAccent: space.settings.paint.primary,
                activate: editing ? nil : { model.chrome.openLocation(model.address) }
            )
            .environment(\.browserAddressEdit, topField ? model.chrome.addressEdit : nil)
            .animation(model.chrome.addressEdit.surfaceAnimation(reduceMotion: reduceMotion), value: editing)
            .modifier(SurfaceToneAppearance())
            // It goes as the field turns into the command palette, as the
            // field's own surface does.
            .animation(handoff.fieldAnimation.unlessReducingMotion(reduceMotion)) {
                $0.opacity(handoff.fieldOpacity)
            }
    }

    /// The search of the Space's Library, led by the Space's crest and
    /// ending with the switch between rows and tiles.
    private func librarySearch(_ surface: BrowserUtilitySurface, in space: SpaceModel) -> some View {
        let sidebar = context.sidebar
        return BrowserUtilitySearchToolbar(
            surface: surface,
            searchText: sidebar.utilitySearchText,
            morphNamespace: context.commandSurfaceNamespace,
            morph: .utilitySearch(spaceID: space.id),
            space: space.identity,
            focusRequest: sidebar.utilityPresentation.searchFocusRequest,
            consumeFocusRequest: { request, surface in
                guard !context.isBeside, !sidebar.spaceAccess.isLocked(space) else { return false }
                return sidebar.utilityPresentation.consumeSearchFocusRequest(request, for: surface)
            }
        )
        // In the field's own ink, as the address field is.
        .modifier(SurfaceToneAppearance())
    }

    private func addressBand(_ space: SpaceModel, showing: SpaceModel? = nil) -> some View {
        SpaceSidebarAddressBand(
            space: space,
            offersSiteControls: !model.browser.isDeleting(space.id),
            selectedTabID: model.browser.selectedTabID(in: space.id),
            pages: model.pages,
            spaceAccess: model.spaceAccess,
            capabilities: BrowserInteractionCapabilities(),
            address: model.addressBinding,
            isAddressEditing: model.isAddressEditingBinding,
            addressSpaceID: { model.addressSpaceID },
            addressFocusRequest: model.chrome.addressFocusRequest,
            activateAddress: { model.chrome.openLocation(model.address) },
            submitAddress: model.submitAddress,
            commandSurfaceNamespace: context.commandSurfaceNamespace,
            commandPaletteHandoff: model.commandPaletteHandoff(reduceMotion: reduceMotion),
            siteControlPresentationChanged: {
                model.chrome.utilityPresentation.setSiteControlPresented($0)
            },
            siteControlContextMenuPresentationChanged: {
                model.chrome.utilityPresentation.setSiteControlContextMenuPresented($0)
            },
            // Down a side, its piece stands in line with the
            // Space's pages.
            horizontalInset: 0,
            // Where the layout's own Site Controls hide, the page's
            // prompts ask from the field, which then holds them.
            held: context.plan.heldButtons(of: piece),
            heldPieces: context,
            showing: showing
        )
        .modifier(SurfaceToneAppearance())
        .environment(\.guardsTitleBarInput, false)
    }

    // MARK: - Actions - Outside a Piece

    /// Opens the palette where the field would.
    static func foldedItem(_ folded: BrowserLayoutFoldedPiece) -> some View {
        let model = folded.context.model
        return Button(String(localized: "Open Location"), systemImage: folded.part.symbol) {
            model.chrome.openLocation(model.address)
        }
    }

    /// A long mark across a row.
    static func rowMark() -> some View {
        Capsule().fill(.tertiary)
            .frame(minWidth: 8, maxWidth: 34).frame(height: BrowserLayoutDiagramDot.stroke + 1)
    }
}
