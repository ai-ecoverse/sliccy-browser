import SwiftUI

/// Crest's shared launcher, presented as an overlay, on the Start Page, or
/// grown out of an address field.
@MainActor
struct BrowserCommandPalette: View {
    /// Holds the palette model lazily inside `@State` so parent `body`
    /// re-evaluations never allocate a throwaway model, read the pasteboard, or
    /// run synchronous FFI ranking queries in `init`.
    @MainActor
    private final class ModelHolder {
        var model: BrowserCommandPaletteModel?

        func resolve(_ make: () -> BrowserCommandPaletteModel) -> BrowserCommandPaletteModel {
            if let model { return model }
            let created = make()
            model = created
            return created
        }
    }

    #if os(macOS)
        @Environment(\.browserAddressEdit) private var addressEdit
    #endif
    let presentation: BrowserCommandPalettePresentation
    /// The window's command-surface namespace, in which an overlay palette
    /// grows out of its Space's address field. Absent where the palette
    /// appears in place.
    let morphNamespace: Namespace.ID?
    let overlayContentLeadingInset: CGFloat
    let overlayContentInsets: EdgeInsets?
    /// The frame of the address field a palette grows out of, in the space
    /// the palette is laid out in.
    let fieldFrame: CGRect?

    private let makeModel: () -> BrowserCommandPaletteModel
    /// Hears of the palette's model once the palette is in its window.
    private let didAppear: (BrowserCommandPaletteModel) -> Void
    @State private var holder = ModelHolder()

    init(
        browser: BrowserStore,
        space: SpaceModel?,
        selectedTabID: UUID?,
        initialQuery: String = "",
        commands: BrowserCommandPaletteCommandRegistry? = nil,
        surface: PaletteSurface = .location,
        pageID: UUID? = nil,
        didAppear: @escaping (BrowserCommandPaletteModel) -> Void = { _ in },
        didCommit: @escaping () -> Void = {},
        animateNavigation: @escaping (() -> Bool) -> Bool = { $0() },
        isSourceAvailable: @escaping (BrowserTabRuntimeAssignment) -> Bool,
        openQuickWindow: @escaping (BrowserTabRuntimeAssignment, URL, String?) -> Bool = { _, _, _ in false },
        dismiss: @escaping () -> Void,
        presentation: BrowserCommandPalettePresentation = .overlay,
        morphNamespace: Namespace.ID? = nil,
        overlayContentLeadingInset: CGFloat = 0,
        overlayContentInsets: EdgeInsets? = nil,
        fieldFrame: CGRect? = nil,
        destination: (any BrowserPaletteDestination)? = nil,
        readPasteboard: @escaping () -> String? = { nil }
    ) {
        self.presentation = presentation
        self.morphNamespace = morphNamespace
        self.overlayContentLeadingInset = overlayContentLeadingInset
        self.overlayContentInsets = overlayContentInsets
        self.fieldFrame = fieldFrame
        self.didAppear = didAppear
        self.makeModel = {
            BrowserCommandPaletteModel(
                browser: browser,
                space: space,
                selectedTabID: selectedTabID,
                initialQuery: initialQuery,
                commands: commands,
                surface: surface,
                pageID: pageID,
                didCommit: didCommit,
                animateNavigation: animateNavigation,
                isSourceAvailable: isSourceAvailable,
                openQuickWindow: openQuickWindow,
                dismiss: dismiss,
                destination: destination,
                readPasteboard: readPasteboard
            )
        }
    }

    var body: some View {
        let model = holder.resolve(makeModel)
        presentationContent(model)
            .onChange(of: model.isCompletionSourceAvailable) { _, available in
                if available { model.sourceBecameAvailable() } else { model.sourceBecameUnavailable() }
            }
            .onChange(of: model.preferences) { _, _ in model.refreshRankedResults() }
            .onChange(of: model.space?.settings.browsingPreferences) { _, _ in model.refreshRankedResults() }
            .onChange(of: model.browser.core.state.searchCatalog) { _, _ in model.refreshRankedResults() }
            .onChange(of: model.browser.core.state.engines) { _, _ in model.refreshRankedResults() }
            // The rows with nothing typed list the Space's tabs, which another
            // window or device can close, open or rename while the palette is up.
            .onChange(of: model.space.map(Self.restingTabs)) { _, _ in model.refreshRestingRows() }
            .onAppear {
                model.appear()
                didAppear(model)
            }
            .onDisappear {
                if !model.isCompletionSourceAvailable { model.sourceBecameUnavailable() }
                model.close()
            }
    }

    @ViewBuilder
    private func presentationContent(_ model: BrowserCommandPaletteModel) -> some View {
        #if os(macOS)
            if let addressEdit, let fieldFrame {
                BrowserAddressResults(edit: addressEdit, model: model, field: fieldFrame)
            } else {
                standalone(model)
            }
        #else
            standalone(model)
        #endif
    }

    private func standalone(_ model: BrowserCommandPaletteModel) -> some View {
        BrowserCommandPaletteContent(
            model: model,
            presentation: presentation,
            morphNamespace: morphNamespace,
            overlayContentLeadingInset: overlayContentLeadingInset,
            overlayContentInsets: overlayContentInsets,
            fieldFrame: fieldFrame
        )
    }

    /// What the rows with nothing typed show of `space`'s tabs.
    private static func restingTabs(of space: SpaceModel) -> [RestingTab] {
        space.tabs.models.map { RestingTab(id: $0.id, title: $0.displayTitle, url: $0.url) }
    }

    /// A tab as the rows with nothing typed show it.
    private struct RestingTab: Equatable {
        let id: UUID
        let title: String
        let url: String?
    }
}

#Preview("Command Palette — Overlay") {
    ZStack {
        CrestBrandTheme.canvas
        BrowserCommandPalette(
            browser: BrowserCommandPalettePreviewFixture.browser,
            space: BrowserCommandPalettePreviewFixture.space,
            selectedTabID: BrowserCommandPalettePreviewFixture.selectedTabID,
            initialQuery: "swift",
            commands: BrowserCommandPalettePreviewFixture.registry,
            isSourceAvailable: { _ in true },
            dismiss: {}
        )
    }
    .frame(width: 980, height: 720)
}

#Preview("Command Palette — Embedded") {
    BrowserCommandPalette(
        browser: BrowserCommandPalettePreviewFixture.browser,
        space: BrowserCommandPalettePreviewFixture.space,
        selectedTabID: BrowserCommandPalettePreviewFixture.selectedTabID,
        commands: BrowserCommandPalettePreviewFixture.registry,
        surface: .embedded,
        isSourceAvailable: { _ in true },
        dismiss: {},
        presentation: .embedded
    )
    .padding(CrestSpacing.large)
    .frame(width: 760)
}
