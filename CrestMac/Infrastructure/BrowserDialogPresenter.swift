import AppKit
import Foundation

// MARK: - Types

struct BrowserFileInputOptions {
    let allowsDirectories: Bool
    let allowsMultipleSelection: Bool
}

@MainActor
final class BrowserDialogPresenter {
    // MARK: - Variables

    /// The window a question attaches to as a sheet: the key or main window,
    /// or Crest's frontmost window while Crest is in the background, so a
    /// question waiting on the person never holds up the rest of Crest, such
    /// as an agent answering a page's dialog.
    private var hostWindow: NSWindow? {
        NSApp.keyWindow ?? NSApp.mainWindow
            ?? NSApp.orderedWindows.first { $0.isVisible && $0.canBecomeKey && $0.sheetParent == nil }
    }

    // MARK: - Actions - Building

    /// The page's server as a dialog names it, which the core formats: its
    /// host, with the port only when it is not the scheme's default.
    static func sourceLabel(for request: URLRequest) -> String {
        guard let url = request.url, let host = url.host(), !host.isEmpty else {
            return ProductIdentity.name
        }
        guard let port = url.port else { return host }
        return AuthenticationSource.label(
            host: host, port: port, scheme: url.scheme, emptyHostLabel: ProductIdentity.name)
    }

    private func makeAlert(message: String, request: URLRequest) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(localized: "\(Self.sourceLabel(for: request)) says")
        alert.informativeText = message
        alert.alertStyle = .informational
        return alert
    }

    // MARK: - Actions - Files

    func presentFileInput(
        options: BrowserFileInputOptions,
        request: URLRequest,
        completion: @escaping @MainActor @Sendable ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose Files for \(Self.sourceLabel(for: request))")
        panel.canChooseFiles = true
        panel.canChooseDirectories = options.allowsDirectories
        panel.allowsMultipleSelection = options.allowsMultipleSelection
        panel.canCreateDirectories = false
        panel.resolvesAliases = true

        present(panel) { response in
            completion(response == .OK ? panel.urls : nil)
        }
    }

    /// Files the person chose that Crest couldn't read. Only macOS denying
    /// access asks something of the person, whether to open the setting that
    /// allows it, so that one is an alert and any other failure is a notice.
    func presentFileAccessFailure(
        _ error: Error,
        request: URLRequest,
        completion: @escaping @MainActor @Sendable () -> Void
    ) {
        let denied =
            (error as NSError).domain == NSCocoaErrorDomain
            && (error as NSError).code == CocoaError.fileReadNoPermission.rawValue
        guard denied else {
            let summary = String(localized: "Crest couldn’t open the selected files.")
            BrowserNoticeCenter.shared.post(.failure("\(summary) \(error.localizedDescription)"))
            completion()
            return
        }
        let alert = makeAlert(
            message: error.localizedDescription + " "
                + String(
                    localized: "Allow Crest in Privacy & Security > Files and Folders, then choose the files again."),
            request: request)
        alert.addButton(withTitle: String(localized: "Open Files and Folders Settings"))
        alert.addButton(withTitle: String(localized: "OK"))
        present(alert) { response in
            if response == .alertFirstButtonReturn, let url = BrowserSystemPermission.files.settingsURL {
                NSWorkspace.shared.open(url)
            }
            completion()
        }
    }

    // MARK: - Actions - System permissions

    /// Explains the second, app-level permission boundary before leaving Crest.
    /// The caller keeps the page's original request pending, then rechecks the
    /// system authorization after Crest becomes active again.
    func recoverGeolocationSystemAuthorization() async {
        guard let settingsURL = BrowserSystemPermission.location.settingsURL else { return }
        await presentSystemPermissionRecovery(
            title: String(localized: "Location Access Is Off for Crest"),
            message: String(
                localized:
                    "macOS is blocking Crest from receiving a location, even when this site is allowed. Turn on Crest in Privacy & Security > Location Services. This request will continue when you return."
            ),
            openButtonTitle: String(localized: "Open Location Settings"),
            settingsURL: settingsURL
        )
    }

    func recoverNotificationSystemAuthorization() async {
        guard let settingsURL = BrowserSystemPermission.notifications.settingsURL else { return }
        await presentSystemPermissionRecovery(
            title: String(localized: "Notifications Are Off for Crest"),
            message: String(
                localized:
                    "macOS is blocking Crest notifications, even when this site is allowed. Turn on Allow notifications for Crest. This request will continue when you return."
            ),
            openButtonTitle: String(localized: "Open Notification Settings"),
            settingsURL: settingsURL
        )
    }

    private func presentSystemPermissionRecovery(
        title: String,
        message: String,
        openButtonTitle: String,
        settingsURL: URL
    ) async {
        let shouldOpen = await withCheckedContinuation { continuation in
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.alertStyle = .warning
            alert.addButton(withTitle: openButtonTitle)
            alert.addButton(withTitle: String(localized: "Not Now"))
            present(alert) { response in
                continuation.resume(
                    returning: response == .alertFirstButtonReturn
                )
            }
        }
        guard shouldOpen, NSWorkspace.shared.open(settingsURL) else { return }
        await waitForApplicationReturn()
    }

    /// Waits for Crest to step aside for System Settings, then to come back.
    private func waitForApplicationReturn() async {
        if NSApp.isActive {
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didResignActiveNotification) {
                break
            }
        }
        if !NSApp.isActive {
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
                break
            }
        }
    }

    // MARK: - Actions - External applications

    /// Shows enough of an external URL to judge it without pasting a whole
    /// tracker-laden query string into an alert.
    static func externalDestinationLabel(for url: URL) -> String {
        let scheme = url.scheme?.lowercased() ?? ""
        if let host = url.host(), !host.isEmpty {
            return "\(scheme)://\(host)"
        }
        let path = url.absoluteString.dropFirst(scheme.count + 1)
        let trimmed = path.prefix(while: { $0 != "?" })
        return trimmed.isEmpty ? url.absoluteString : "\(scheme):\(trimmed)"
    }

    // MARK: - Actions - Agents

    /// Whether `agent`, which macOS vouches for by its code signature, may use
    /// Crest. The question names the program macOS verified, never what the
    /// agent says of itself, except for a general interpreter, whose approval
    /// covers the agent by the name it gives. Crest comes forward, since the
    /// person is likely in the agent's terminal when it asks, and declining is
    /// the default. A `dismissal` closes the question unanswered.
    func approveAgent(
        _ agent: BrowserAgentPeer.Program, client: AgentClientInfo?, dismissal: BrowserPromptDismissal? = nil
    ) async -> Bool {
        await withCheckedContinuation { continuation in
            let alert = NSAlert()
            alert.messageText = String(localized: "Allow “\(agent.name)” to use Crest?")
            // A signed program is known by its signer; an unsigned one only by
            // where it is.
            var lines =
                agent.signer.map { [String(localized: "Signed by \($0).")] }
                ?? [String(localized: "This program isn’t signed by a developer."), agent.path]
            if agent.isInterpreter, let named = client.map({ Self.shown($0.name) }), !named.isEmpty {
                lines.append(
                    String(
                        localized:
                            "\(agent.name) runs other programs. Allowing it lets any program it runs that calls itself “\(named)” use Crest."
                    ))
            }
            lines.append(
                String(
                    localized:
                        "It can read and act on tabs and history in the Spaces you choose in Settings › Agents, and open windows. Every tab it uses shows its badge."
                ))
            alert.informativeText = lines.joined(separator: "\n\n")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Don’t Allow"))
            alert.addButton(withTitle: String(localized: "Allow"))
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            present(alert, comesForward: true, dismissal: dismissal) { response in
                continuation.resume(returning: response == .alertSecondButtonReturn)
            }
        }
    }

    /// Whether the agent may remove every visit to an address from a Space's
    /// history. Keeping the history is the default, and Crest comes forward,
    /// since the person is likely in the agent's terminal when it asks.
    func approveHistoryDeletion(_ deletion: BrowserAgentHistoryDeletion, dismissal: BrowserPromptDismissal? = nil)
        async -> Bool
    {
        await withCheckedContinuation { continuation in
            let alert = NSAlert()
            let agent = Self.shown(deletion.agentName)
            let space = Self.shown(deletion.spaceName)
            alert.messageText = String(localized: "Let “\(agent)” delete history?")
            alert.informativeText = String(
                localized:
                    "It removes every visit to \(Self.shown(address: deletion.address)) from the \(space) Space’s history."
            )
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Keep History"))
            alert.addButton(withTitle: String(localized: "Delete"))
            alert.buttons[1].hasDestructiveAction = true
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            present(alert, comesForward: true, dismissal: dismissal) { response in
                continuation.resume(returning: response == .alertSecondButtonReturn)
            }
        }
    }

    /// Whether the agent may open a window, and whether it may again without
    /// asking until it disconnects. Not opening one is the default, and Crest
    /// comes forward, since the person is likely in the agent's terminal when
    /// it asks.
    func approveWindow(_ opening: BrowserAgentWindowOpening, dismissal: BrowserPromptDismissal? = nil) async
        -> BrowserAgentAnswer
    {
        await withCheckedContinuation { continuation in
            let alert = NSAlert()
            alert.messageText = opening.kind.question(naming: Self.shown(opening.agentName))
            if let detail = opening.kind.detail(
                space: opening.spaceName.map { Self.shown($0) },
                address: opening.address.map { Self.shown(address: $0) })
            {
                alert.informativeText = detail
            }
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Don’t Allow"))
            alert.addButton(withTitle: String(localized: "Allow"))
            alert.showsSuppressionButton = !opening.kind.asksEachTime
            alert.suppressionButton?.title = String(localized: "Don’t ask again until it disconnects")
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            present(alert, comesForward: true, dismissal: dismissal) { [weak alert] response in
                guard response == .alertSecondButtonReturn else { return continuation.resume(returning: .declined) }
                let lasts = alert?.suppressionButton?.state == .on
                continuation.resume(returning: lasts ? .whileConnected : .once)
            }
        }
    }

    /// Whether the agent may run a command that asks every time. Not running it
    /// is the default, and Crest comes forward, since the person is likely in
    /// the agent's terminal when it asks.
    func approveCommand(_ use: BrowserAgentCommandUse, dismissal: BrowserPromptDismissal? = nil) async -> Bool {
        await withCheckedContinuation { continuation in
            let alert = NSAlert()
            let (agent, title) = (Self.shown(use.agentName), String(localized: use.command.title))
            alert.messageText = String(localized: "Let “\(agent)” use “\(title)”?")
            alert.informativeText = String(
                localized: "It uses it from “\(Self.shown(use.tabTitle))” in the \(Self.shown(use.spaceName)) Space.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Don’t Allow"))
            alert.addButton(withTitle: String(localized: "Allow"))
            if !NSApp.isActive { NSApp.requestUserAttention(.criticalRequest) }
            present(alert, comesForward: true, dismissal: dismissal) { response in
                continuation.resume(returning: response == .alertSecondButtonReturn)
            }
        }
    }

    /// `name` as a question may show it: without control or formatting
    /// characters, such as the ones that reverse text, and at most 64
    /// characters.
    private static func shown(_ name: String) -> String {
        printable(name).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(64).description
    }

    /// `address` as a question may show it: without control or formatting
    /// characters, and at most 200 characters, cut in the middle.
    private static func shown(address: String) -> String {
        let kept = printable(address)
        guard kept.count > 200 else { return kept }
        return "\(kept.prefix(120))…\(kept.suffix(79))"
    }

    /// `text` without control or formatting characters.
    private static func printable(_ text: String) -> String {
        let kept = text.unicodeScalars.filter { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .privateUse, .unassigned: false
            default: true
            }
        }
        return String(String.UnicodeScalarView(kept))
    }

    // MARK: - Actions - Presentation

    // A `dismissal` closes the sheet once its question no longer waits; the
    // sheet then answers as declined.

    /// Shows `alert` as a sheet on the window Crest hosts questions on, or on
    /// its own while Crest has none. One that `comesForward` activates Crest
    /// first, so the person sees it.
    private func present(
        _ alert: NSAlert,
        comesForward: Bool = false,
        dismissal: BrowserPromptDismissal? = nil,
        completion: @escaping @MainActor @Sendable (NSApplication.ModalResponse) -> Void
    ) {
        if comesForward, !NSApp.isActive {
            NSApp.activate(ignoringOtherApps: true)
        }
        guard let window = hostWindow else {
            dismissal?.attach { [weak alert] in
                guard let alert, alert.window.isVisible else { return }
                NSApp.stopModal(withCode: .cancel)
            }
            completion(alert.runModal())
            return
        }
        dismissal?.attach { [weak window, weak alert] in
            guard let window, let alert, alert.window.sheetParent === window else { return }
            window.endSheet(alert.window, returnCode: .cancel)
        }
        alert.beginSheetModal(for: window, completionHandler: completion)
    }

    private func present(
        _ panel: NSOpenPanel,
        completion: @escaping @MainActor @Sendable (NSApplication.ModalResponse) -> Void
    ) {
        guard let window = hostWindow else {
            completion(panel.runModal())
            return
        }
        panel.beginSheetModal(for: window, completionHandler: completion)
    }
}
