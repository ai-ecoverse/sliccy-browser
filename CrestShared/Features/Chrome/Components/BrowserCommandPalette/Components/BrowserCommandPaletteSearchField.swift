import SwiftUI

struct BrowserCommandPaletteSearchField: View {
    let model: BrowserCommandPaletteModel
    let presentation: BrowserCommandPalettePresentation
    let queryIsFocused: FocusState<Bool>.Binding

    @Environment(\.browserAddressEdit) private var edit
    @ScaledMetric private var fieldHeight: CGFloat

    init(
        model: BrowserCommandPaletteModel, presentation: BrowserCommandPalettePresentation,
        queryIsFocused: FocusState<Bool>.Binding
    ) {
        self.model = model
        self.presentation = presentation
        self.queryIsFocused = queryIsFocused
        _fieldHeight = ScaledMetric(
            wrappedValue: presentation.input.fieldHeight, relativeTo: presentation.input.textStyle)
    }

    var body: some View {
        HStack(spacing: CrestSpacing.medium) {
            if presentation.input.showsSearchGlyph {
                Image(systemName: "magnifyingglass")
                    .font(.system(presentation.input.textStyle, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            activeChip

            BrowserPlatformCommandPaletteField(
                model: model,
                presentation: presentation,
                identifier: presentation.fieldIdentifier,
                focused: queryIsFocused.wrappedValue
            )
            .focused(queryIsFocused)
            .frame(height: fieldHeight)

            offer

            if presentation.showsCloseButton {
                Button(PaletteLabel.close.text, systemImage: "xmark", action: model.dismiss)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, edit == nil ? presentation.input.horizontalPadding : 0)
        .frame(minHeight: presentation.input.minimumHeight)
    }

    /// The search provider or scope the palette is narrowed to, which leaves
    /// it when clicked.
    @ViewBuilder
    private var activeChip: some View {
        if let provider = model.activeProvider {
            Button {
                model.leaveScope()
            } label: {
                BrowserSearchProviderPill(
                    provider: provider, showsCloseControl: true, isInteractive: true, profileID: model.space?.profileID)
            }
            .buttonStyle(.browserPaletteChip)
            .help(model.leaveSearchTitle ?? "")
            .accessibilityLabel(model.leaveSearchLabel ?? "")
            .accessibilityIdentifier("command-palette-provider-token")
        } else if let scope = model.activeScope {
            Button {
                model.leaveScope()
            } label: {
                BrowserPaletteScopeChip(scope: scope, showsCloseControl: true, isInteractive: true)
            }
            .buttonStyle(.browserPaletteChip)
            .help(model.leaveSearchTitle ?? "")
            .accessibilityLabel(model.leaveSearchLabel ?? "")
            .accessibilityIdentifier("command-palette-scope-token")
        }
    }

    /// What Tab does next: enter the provider whose shortcut the text is,
    /// accept the completion, or enter the provider or scope the text names.
    @ViewBuilder
    private var offer: some View {
        if let offer = model.providerOffer {
            Button {
                model.takeOffer(.paletteProviderMove(offer))
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    BrowserSearchProviderPill(
                        provider: offer.provider, isInteractive: true, profileID: model.space?.profileID)
                    tabHint
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.browserPaletteChip)
            .help("Press Tab to \(offer.provider.actionTitle)")
            .accessibilityLabel(Text(verbatim: offer.provider.actionTitle))
            .accessibilityHint("Press Tab, enter your query, then press Return.")
            .accessibilityIdentifier("command-palette-provider-offer")
        } else if let completion = model.urlCompletion {
            Button {
                model.acceptURLCompletion()
            } label: {
                tabHint
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(Text(PaletteLabel.acceptCompletionHelp.text))
            .accessibilityLabel(Text(PaletteLabel.acceptCompletion.text))
            .accessibilityValue(completion.accepted)
            .accessibilityHint("Fills the address without opening it. Press Tab or Right Arrow to accept.")
            .accessibilityIdentifier("command-palette-accept-completion")
        } else if let offer = model.scopeOffer {
            Button {
                model.takeOffer(.paletteScopeMove(offer))
            } label: {
                HStack(spacing: CrestSpacing.small) {
                    BrowserPaletteScopeChip(scope: offer.scope, isInteractive: true)
                    tabHint
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.browserPaletteChip)
            .accessibilityLabel(Text("Search \(Text(offer.scope.title))"))
            .accessibilityIdentifier("command-palette-scope-offer")
        }
    }

    private var tabHint: some View {
        #if os(macOS)
            Label(PaletteLabel.tabKey.text, systemImage: "arrow.right.to.line")
                .font(.caption)
        #else
            Image(systemName: "arrow.right.to.line")
        #endif
    }
}

#if DEBUG
    #Preview("Search field") {
        @Previewable @FocusState var focused: Bool
        BrowserCommandPaletteSearchField(
            model: BrowserCommandPalettePreviewFixture.model(query: "swift"), presentation: .overlay,
            queryIsFocused: $focused
        )
        .padding().frame(width: 600)
    }
#endif
