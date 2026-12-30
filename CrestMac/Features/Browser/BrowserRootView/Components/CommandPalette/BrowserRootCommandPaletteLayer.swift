import AppKit
import SwiftUI

struct BrowserRootCommandPaletteLayer: View {
    let model: BrowserRootModel
    let shortcuts: BrowserShortcutStore?
    var spaceSettingsPresentation: BrowserSpaceSettingsPresentationState? = nil
    let commandSurfaceNamespace: Namespace.ID
    var contentInsets = EdgeInsets()
    /// Where the layer starts in its window, which the address field's place
    /// is measured in.
    var origin = CGPoint.zero

    @Environment(\.browserMacWindows) private var windows
    @Environment(\.layoutDirection) private var layoutDirection

    @Environment(\.colorScheme) private var colorScheme

    @State private var editingSource: BrowserCommandPalettePresentationIdentity?

    var body: some View {
        let chrome = model.chrome
        let source = chrome.commandPaletteMode.map {
            BrowserCommandPalettePresentationIdentity(
                mode: $0, space: paletteSpace, source: model.selectedTabAssignment)
        }
        Group {
            if let editingSource, chrome.isEditingLocation, editingSource != source || !model.editsTopAddress {
                // A change of source or placement must not carry the previous
                // page's query into another field.
                Color.clear.onAppear { chrome.dismissCommandPalette() }
            } else if model.editsTopAddress, let mode = chrome.commandPaletteMode {
                palette(for: mode, dismiss: model.chrome.dismissCommandPalette)
                    .environment(\.browserAddressEdit, model.chrome.addressEdit)
                    .onAppear { editingSource = source }
                    .onChange(of: chrome.addressFieldPlace.isInView(of: chrome.windowSize), initial: true) {
                        _, visible in
                        if !visible { model.chrome.dismissCommandPalette() }
                    }
            } else {
                // On the window's stage, which plays the palette's arrival and
                // departure in Core Animation.
                BrowserCommandPaletteStageLayer(
                    mode: model.isCommandPaletteShown ? model.chrome.commandPaletteMode : nil,
                    dimsWindow: field == nil,
                    comesFromBelow: field?.edge == .bottom,
                    dismiss: model.chrome.dismissCommandPalette,
                    palette: palette(for:dismiss:)
                )
            }
        }
        .onChange(of: chrome.isEditingLocation) { _, editing in
            if !editing { editingSource = nil }
        }
    }

    /// The address field the palette stands at, read here so only the palette
    /// follows it: none for one opened over the window's middle, or over the
    /// Space manager, which covers the field.
    private var field: BrowserLayoutFieldPlace.Place? {
        guard model.chrome.paletteStandsAtField, !model.browser.showsSpaceManager else { return nil }
        return model.chrome.addressFieldPlace.place
    }

    /// The palette `mode` opens, over the Space the window shows, which
    /// `dismiss` closes.
    private func palette(for mode: BrowserCommandPaletteMode, dismiss: @escaping () -> Void) -> some View {
        BrowserCommandPalette(
            browser: model.browser,
            space: paletteSpace,
            selectedTabID: model.browser.shownTab?.id,
            initialQuery: mode.initialQuery,
            commands: model.paletteRegistry(
                windows: windows, layoutDirection: layoutDirection, shortcuts: shortcuts,
                settings: spaceSettingsPresentation),
            surface: mode.surface,
            didAppear: { [chrome = model.chrome] in chrome.openPalette = $0 },
            didCommit: model.paletteDidCommit,
            isSourceAvailable: model.isPaletteSourceAvailable,
            openQuickWindow: { source, url, fallbackInput in
                model.openPaletteQuickWindow(url, from: source, fallbackInput: fallbackInput, windows: windows)
            },
            dismiss: dismiss,
            presentation: field.map { $0.edge == .bottom ? .risingFromBar : .droppingFromBar } ?? .overlay,
            morphNamespace: commandSurfaceNamespace,
            overlayContentInsets: contentInsets,
            fieldFrame: field?.frame.offsetBy(dx: -origin.x, dy: -origin.y),
            destination: model.emptySelectionPaletteActions,
            readPasteboard: BrowserPasteboardStringCache.currentString
        )
        .id(
            BrowserCommandPalettePresentationIdentity(
                mode: mode,
                space: paletteSpace,
                source: model.selectedTabAssignment
            )
        )
        // The same scheme as the address field it grows out of.
        .environment(\.colorScheme, paletteColorScheme)
    }

    /// The palette's scheme: the material color's, over the Space it searches.
    private var paletteColorScheme: ColorScheme {
        let spaceScheme = paletteSpace?.shown.paint.colorScheme(over: colorScheme) ?? colorScheme
        return SurfaceTone.shownScheme(over: spaceScheme, window: colorScheme)
    }

    /// The Space the window shows, unless it is being deleted.
    private var paletteSpace: SpaceModel? {
        model.browser.shownSpace
    }
}

/// Caches the pasteboard string by `changeCount` so opening the command
/// palette skips repeated `pboard` IPC when the clipboard has not changed.
@MainActor
enum BrowserPasteboardStringCache {
    private static var lastChangeCount = Int.min
    private static var lastString: String?

    static func currentString() -> String? {
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        if count == lastChangeCount {
            return lastString
        }
        guard pasteboard.availableType(from: [.string]) != nil else {
            lastChangeCount = count
            lastString = nil
            return nil
        }
        // Only cache non-nil reads when a string type is advertised so a
        // transient pasteboard-provider timeout stays retryable.
        guard let value = pasteboard.string(forType: .string) else {
            return nil
        }
        lastChangeCount = count
        lastString = value
        return value
    }
}
