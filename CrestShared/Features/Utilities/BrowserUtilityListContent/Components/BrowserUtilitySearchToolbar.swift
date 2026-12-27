import SwiftUI

struct BrowserUtilitySearchToolbar: View {
    // MARK: - Static Variables

    private static let crestSize: CGFloat = 16
    private static let crestLockSize: CGFloat = 4
    /// A Space's search is the address field it stands in for, to the point.
    private static let fieldMetrics = BrowserSidebarAddressFieldMetrics.pointer

    // MARK: - Variables

    let surface: BrowserUtilitySurface
    @Binding var searchText: String
    let morphNamespace: Namespace.ID
    /// The identity the toolbar shares with the address field it stands in
    /// for.
    let morph: BrowserCommandSurfaceMorph
    /// The Space the search names and leads with the crest of, or nil for a
    /// search that leads with the magnifier.
    var space: BrowserSpaceIdentity? = nil
    var focusRequest = 0
    var consumeFocusRequest: @MainActor (Int, BrowserUtilitySurface) -> Bool = { _, _ in false }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction: BrowserSidebarInteractionState?
    @FocusState private var isSearchFocused: Bool
    /// What the sidebar knows this search by.
    @State private var id = UUID()
    @State private var isMounted = false
    @State private var hasGrownCrest = false

    var body: some View {
        HStack(spacing: 6) {
            // As tall as the address field it stands in for.
            let field =
                searchField
                .onChange(of: focusRequest) { focusSearchIfRequested() }
                .onAppear {
                    isMounted = true
                    focusSearchIfRequested()
                }
                .onChange(of: isSearchFocused) { _, isFocused in
                    if isFocused {
                        sidebarInteraction?.beginSearching(in: id)
                    } else {
                        sidebarInteraction?.endSearching(in: id)
                    }
                }
                .onDisappear {
                    isMounted = false
                    sidebarInteraction?.endSearching(in: id)
                }

            #if os(macOS)
                field
            #else
                field
                    .matchedGeometryEffect(
                        id: morph,
                        in: morphNamespace,
                        properties: .frame,
                        anchor: .center,
                        isSource: true
                    )
            #endif

        }
        .accessibilityElement(children: .contain)
    }

    /// The search: in a Space's Library, the address field it takes the
    /// place of, in that field's band, gutters and type, led by the Space's
    /// crest where the field shows its lock and ending with the list's own
    /// controls where it shows the site's; elsewhere, the design system's
    /// search field.
    @ViewBuilder
    private var searchField: some View {
        if let space {
            let metrics = Self.fieldMetrics
            HStack(spacing: metrics.contentSpacing) {
                // The crest grows in as the search takes the address field's
                // place.
                BrowserSpaceSymbolArtwork(identity: space, size: Self.crestSize, lockSize: Self.crestLockSize)
                    .scaleEffect(hasGrownCrest ? 1 : CrestMotion.entranceScale)
                    .frame(width: metrics.leadingGlyphSlot, height: metrics.leadingGlyphSlot)
                    .onAppear {
                        withAnimation(CrestMotion.spaceSwipe.unlessReducingMotion(reduceMotion)) {
                            hasGrownCrest = true
                        }
                    }
                    .accessibilityHidden(true)
                TextField(prompt, text: $searchText, prompt: Text(verbatim: ""))
                    .textFieldStyle(.plain)
                    .font(.callout)
                    // Centred as the address is, on the field rather than
                    // between its controls.
                    .multilineTextAlignment(.center)
                    .overlay { promptLabel }
                    .animation(CrestMotion.addressSwap.unlessReducingMotion(reduceMotion), value: surface)
                    .labelsHidden()
                    .accessibilityLabel(prompt)
                    .focused($isSearchFocused)
                if !searchText.isEmpty {
                    BrowserSidebarAddressClearButton(text: $searchText, font: metrics.clearControlFont)
                } else {
                    Color.clear.frame(width: metrics.leadingGlyphSlot, height: metrics.leadingGlyphSlot)
                }
            }
            .browserAddressFieldSurface(
                metrics: metrics, progress: 0, isLoading: false, isEditing: isSearchFocused,
                ownAccent: space.paint.primary)
        } else {
            CrestSearchField(
                text: $searchText, isFocused: $isSearchFocused, height: BrowserChromeLayout.addressHeight
            ) {
                TextField(prompt, text: $searchText)
            }
        }
    }

    private var prompt: String {
        guard let space else { return String(localized: surface.searchPrompt) }
        return surface.searchPrompt(in: space.name)
    }

    /// The prompt over an empty search, which pops out as the Library shows
    /// another view and that view's pops in, as the address field's does
    /// when the window shows another Space. It ends with an ellipsis when the
    /// Space's name makes it too long for the field.
    @ViewBuilder
    private var promptLabel: some View {
        if searchText.isEmpty {
            BrowserAddressSwap(swapID: surface) {
                Text(verbatim: prompt)
                    .font(.callout)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Only a mounted field may consume pending input; acknowledgement prevents replay on a later mount.
    private func focusSearchIfRequested() {
        guard isMounted, consumeFocusRequest(focusRequest, surface) else { return }
        isSearchFocused = true
    }
}

#if DEBUG
    #Preview("Search") {
        @Previewable @State var query = ""
        @Previewable @Namespace var namespace
        BrowserUtilitySearchToolbar(
            surface: .history, searchText: $query, morphNamespace: namespace,
            morph: .utilitySearch(spaceID: SessionState.Seed.preview.spaces[0].id)
        )
        .padding().frame(width: 360)
    }
#endif
