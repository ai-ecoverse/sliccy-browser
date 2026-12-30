#if CREST_CHROMIUM_HOST
    import AppKit

    /// The native shell never starts Chromium to answer a window or shortcut
    /// hook. Once its runtime is ready it forwards only the engine's own work.
    @MainActor
    final class ChromiumRuntimeShell: BrowserMacEngineHost {
        // MARK: - Variables

        /// Named from the launch on, before the engine starts, so what shows it
        /// needs no word of the start.
        var aboutCredits: String? { ChromiumComposition.chromiumEngine?.version.map { "Chromium \($0)" } }
        var importedExtensionInstaller: (any BrowserImportedExtensionInstalling)? { ChromiumComposition.extensions }
        var extensionMenuAnswers: (any BrowserExtensionMenuAnswering)? { ChromiumComposition.extensions }

        // MARK: - Actions - Windows

        func windowClosed(_ windowID: UUID, releasingProfiles profileIDs: [UUID]) {
            ChromiumComposition.engineHost?.disposePages([], windows: [windowID], releaseProfiles: profileIDs)
        }

        func extensionWindowClosed(_ windowID: UUID) {
            ChromiumComposition.engineHost?.extensionWindowClosed(windowID)
        }

        // MARK: - Actions - Shortcuts

        func handleUnclaimedShortcut(_ event: NSEvent, page: BrowserPage) -> Bool {
            guard let host = ChromiumComposition.engineHost else { return false }
            return ChromiumShellHost(host: host).handleUnclaimedShortcut(event, page: page)
        }

        // MARK: - Actions - Extensions

        func opensExtensions(in space: SpaceModel, page: BrowserPage?) -> Bool {
            guard let host = ChromiumComposition.engineHost else { return false }
            return ChromiumShellHost(host: host).opensExtensions(in: space, page: page)
        }

        func openNextExtension(in space: SpaceModel, page: BrowserPage?, window: NSWindow?) {
            guard let host = ChromiumComposition.engineHost else { return }
            ChromiumShellHost(host: host).openNextExtension(in: space, page: page, window: window)
        }
    }
#endif
