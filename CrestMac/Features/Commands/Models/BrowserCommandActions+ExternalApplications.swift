import AppKit

extension BrowserCommandActions {
    // MARK: - Actions - External Applications

    /// Only a typed address with an installed handler gets an app action.
    func externalApplicationName(for text: String) -> String? {
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.contains(":"), let url = URL(string: address, encodingInvalidCharacters: false),
            url.scheme != nil, SchemeHandling.disposition(for: url, isAppInitiated: true) == .handOff,
            let application = NSWorkspace.shared.urlForApplication(toOpen: url)
        else { return nil }
        return application.deletingPathExtension().lastPathComponent
    }

    /// A typed link has no requesting site. Ask once in its own window,
    /// without spending or saving any site's permission.
    func openExternalApplication(_ link: BrowserCopiedLink, isCurrent: @escaping @MainActor () -> Bool) async throws
        -> Bool
    {
        guard let window = NSApp.keyWindow as? BrowserMacWindow, window.windowID == browser.windowID,
            window.attachedSheet == nil, isCurrent(), let url = link.url, let scheme = url.scheme,
            let application = NSWorkspace.shared.urlForApplication(toOpen: url)
        else { return false }
        let alert = NSAlert()
        alert.messageText = String(localized: "Open this “\(scheme)” link in another app?")
        alert.informativeText = BrowserDialogPresenter.externalDestinationLabel(for: url)
        let name = application.deletingPathExtension().lastPathComponent
        alert.addButton(withTitle: String(localized: "Open in \(name)"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn,
            window.isVisible, !window.isMiniaturized, isCurrent(),
            NSWorkspace.shared.urlForApplication(toOpen: url) == application
        else { return false }
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: application, configuration: .init())
        return true
    }
}
