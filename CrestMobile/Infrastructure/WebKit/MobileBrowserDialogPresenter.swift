import Dispatch
import Observation
import UIKit
import UniformTypeIdentifiers
import WebKit

/// Shows alerts, share sheets and pickers over the window that asked for
/// them: the one its view is in, or its scene's while the view is in none.
/// Only what belongs to no window, such as a finished download's notice,
/// shows over the window the person is using.
@MainActor
struct MobileBrowserDialogPresenter {
    // MARK: - Static Variables

    /// The key window of a scene in front, or of any scene without one.
    private static var windowInUse: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.filter { $0.activationState == .foregroundActive }.compactMap(\.keyWindow).first
            ?? scenes.compactMap(\.keyWindow).first
    }

    // MARK: - Variables

    private weak var view: UIView?
    private let anchor: MobileWindowAnchor?

    private var window: UIWindow? { view?.window ?? anchor?.window ?? Self.windowInUse }

    /// The view controller nothing covers in the window, or nil without a
    /// window to show anything over.
    var topViewController: UIViewController? {
        var current = window?.rootViewController
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }

    // MARK: - Initializers

    init(for view: UIView? = nil, in anchor: MobileWindowAnchor?) {
        self.view = view
        self.anchor = anchor
    }

    // MARK: - Actions - Prompts

    // A `dismissal` closes the alert once its question no longer waits.

    func presentAlert(
        message: String,
        request: URLRequest,
        display: PromptDisplay? = nil,
        dismissal: BrowserPromptDismissal? = nil,
        completion: @escaping @MainActor @Sendable () -> Void
    ) {
        let alert = UIAlertController(
            title: display?.title ?? PromptLabel.scriptSource.formatted(Self.sourceLabel(for: request)),
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.isDefault)?.title ?? String(localized: PromptLabel.okay.text),
                style: .default
            ) { _ in completion() })
        present(alert, dismissal: dismissal, fallback: completion)
    }

    func presentConfirmation(
        message: String,
        request: URLRequest,
        display: PromptDisplay? = nil,
        dismissal: BrowserPromptDismissal? = nil,
        completion: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        let alert = UIAlertController(
            title: display?.title ?? PromptLabel.scriptSource.formatted(Self.sourceLabel(for: request)),
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.answersEscape)?.title
                    ?? String(localized: PromptLabel.cancel.text), style: .cancel
            ) { _ in completion(false) })
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.isDefault)?.title ?? String(localized: PromptLabel.okay.text),
                style: .default
            ) { _ in completion(true) })
        present(alert, dismissal: dismissal) { completion(false) }
    }

    /// Asks whether to leave a page that may lose what was typed into it. Stay
    /// is the cancel, so nothing but Leave loses it.
    func presentBeforeUnload(
        request: URLRequest,
        display: PromptDisplay? = nil,
        dismissal: BrowserPromptDismissal? = nil,
        completion: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        let alert = UIAlertController(
            title: display?.title ?? String(localized: PromptLabel.leavePageQuestion.text),
            message: display?.paragraphs.first
                ?? PromptLabel.unsavedChanges.formatted(Self.sourceLabel(for: request)),
            preferredStyle: .alert
        )
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.answersEscape)?.title
                    ?? String(localized: PromptLabel.stayOnPage.text), style: .cancel
            ) { _ in completion(false) })
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.isDefault)?.title
                    ?? String(localized: PromptLabel.leavePage.text), style: .destructive
            ) { _ in completion(true) })
        present(alert, dismissal: dismissal) { completion(false) }
    }

    func presentPrompt(
        message: String,
        defaultText: String?,
        request: URLRequest,
        display: PromptDisplay? = nil,
        dismissal: BrowserPromptDismissal? = nil,
        completion: @escaping @MainActor @Sendable (String?) -> Void
    ) {
        let alert = UIAlertController(
            title: display?.title ?? PromptLabel.scriptSource.formatted(Self.sourceLabel(for: request)),
            message: message,
            preferredStyle: .alert
        )
        alert.addTextField { $0.text = defaultText }
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.answersEscape)?.title
                    ?? String(localized: PromptLabel.cancel.text), style: .cancel
            ) { _ in completion(nil) })
        alert.addAction(
            UIAlertAction(
                title: display?.actions.first(where: \.isDefault)?.title ?? String(localized: PromptLabel.okay.text),
                style: .default
            ) { [weak alert] _ in
                completion(alert?.textFields?.first?.text)
            })
        present(alert, dismissal: dismissal) { completion(nil) }
    }

    /// Keeps the originating web request alive while the person repairs the
    /// app-level permission in Settings, then lets the coordinator recheck it.
    func recoverGeolocationSystemAuthorization() async {
        guard
            let settingsURL = URL(
                string: UIApplication.openSettingsURLString
            )
        else { return }
        let shouldOpen = await withCheckedContinuation { continuation in
            let alert = UIAlertController(
                title: String(localized: "Location Access Is Off for Crest"),
                message: String(
                    localized:
                        "iOS is blocking Crest from receiving a location, even when this site is allowed. Turn on Location for Crest in Settings. This request will continue when you return."
                ),
                preferredStyle: .alert
            )
            alert.addAction(
                UIAlertAction(title: String(localized: "Not Now"), style: .cancel) { _ in
                    continuation.resume(returning: false)
                })
            alert.addAction(
                UIAlertAction(title: String(localized: "Open Settings"), style: .default) { _ in
                    continuation.resume(returning: true)
                })
            present(alert) {
                continuation.resume(returning: false)
            }
        }
        guard shouldOpen,
            await UIApplication.shared.open(settingsURL)
        else { return }
        // Waits for Crest to step aside for Settings, then to come back.
        if UIApplication.shared.applicationState == .active {
            for await _ in NotificationCenter.default.notifications(named: UIApplication.willResignActiveNotification) {
                break
            }
        }
        if UIApplication.shared.applicationState != .active {
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                break
            }
        }
    }

    /// Asks before Crest leaves the browser for another application. Cancelling
    /// is not offered as a saved block, so declining refuses this one hand-off
    /// rather than silently muting the site for good.
    func presentExternalApplicationPermission(
        origin: SiteOrigin,
        destinationURL: URL,
        spaceName: String,
        dismissal: BrowserPromptDismissal? = nil
    ) async -> BrowserExternalSchemePromptResponse {
        let scheme = destinationURL.scheme?.lowercased() ?? "link"
        return await withCheckedContinuation { continuation in
            // An action or the question's dismissal answers, whichever comes first.
            let answer = AlertAnswer(continuation)
            let alert = UIAlertController(
                title: String(localized: "Open this “\(scheme)” link in another app?"),
                message: String(
                    localized:
                        "\(origin.host) wants to leave Crest and open \(Self.externalDestinationLabel(for: destinationURL)). The choice belongs only to the \(spaceName) Space."
                ),
                preferredStyle: .alert
            )
            alert.addAction(
                UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in
                    answer.resume(.cancel)
                })
            alert.addAction(
                UIAlertAction(title: String(localized: "Open"), style: .default) { _ in
                    answer.resume(.open)
                })
            alert.addAction(
                UIAlertAction(title: String(localized: "Always Allow"), style: .default) { _ in
                    answer.resume(.openAndRemember)
                })
            dismissal?.attach { answer.resume(.cancel) }
            present(alert, dismissal: dismissal) {
                answer.resume(.cancel)
            }
        }
    }

    /// Shows enough of an external URL to judge it without pasting a whole
    /// tracker-laden query string into an alert.
    static func externalDestinationLabel(for url: URL) -> String {
        let scheme = url.scheme?.lowercased() ?? ""
        if let host = url.host(), !host.isEmpty {
            return "\(scheme)://\(host)"
        }
        let remainder = url.absoluteString.dropFirst(scheme.count + 1)
        let trimmed = remainder.prefix(while: { $0 != "?" })
        return trimmed.isEmpty ? url.absoluteString : "\(scheme):\(trimmed)"
    }

    func presentHTTPAuthentication(
        prompt: BrowserHTTPAuthenticationPrompt,
        spaceName: String,
        dismissal: BrowserPromptDismissal? = nil
    ) async -> BrowserHTTPAuthenticationPromptResponse? {
        let descriptor = prompt.descriptor
        var paragraphs: [String] = []
        if let realm = descriptor.realm, !realm.isEmpty {
            paragraphs.append(PromptLabel.realm.formatted(realm))
        }
        paragraphs.append((prompt.allowsSaving ? PromptLabel.signInKept : .signInNotKept).formatted(spaceName))
        if descriptor.previousFailureCount > 0 {
            paragraphs.append(String(localized: PromptLabel.credentialsRejected.text))
        }
        if !descriptor.isSecureTransport {
            paragraphs.append(String(localized: PromptLabel.insecureSignIn.text))
        }

        let alert = UIAlertController(
            title: PromptLabel.signInSource.formatted(descriptor.source),
            message: paragraphs.joined(separator: "\n\n"),
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = String(localized: PromptLabel.username.text)
            field.text = prompt.suggestedUsername
            field.textContentType = .username
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
        }
        alert.addTextField { field in
            field.placeholder = String(localized: PromptLabel.password.text)
            field.isSecureTextEntry = true
            field.textContentType = .password
        }
        return await withCheckedContinuation { continuation in
            // An action or the question's dismissal answers, whichever comes first.
            let answer = AlertAnswer(continuation)
            alert.addAction(
                UIAlertAction(title: String(localized: PromptLabel.cancel.text), style: .cancel) { _ in
                    answer.resume(nil)
                })
            alert.addAction(
                UIAlertAction(title: String(localized: "Sign In Once"), style: .default) { [weak alert] _ in
                    answer.resume(
                        Self.authenticationResponse(
                            from: alert,
                            shouldSave: false
                        ))
                })
            if prompt.allowsSaving {
                alert.addAction(
                    UIAlertAction(title: String(localized: "Sign In & Save"), style: .default) { [weak alert] _ in
                        answer.resume(
                            Self.authenticationResponse(
                                from: alert,
                                shouldSave: true
                            ))
                    })
            }
            dismissal?.attach { answer.resume(nil) }
            present(alert, dismissal: dismissal) { answer.resume(nil) }
        }
    }

    private static func authenticationResponse(
        from alert: UIAlertController?,
        shouldSave: Bool
    ) -> BrowserHTTPAuthenticationPromptResponse {
        let fields = alert?.textFields ?? []
        return BrowserHTTPAuthenticationPromptResponse(
            username: fields.first?.text ?? "",
            password: fields.dropFirst().first?.text ?? "",
            shouldSave: shouldSave
        )
    }

    /// Hands the finished download at `url` to `destination`, or says the
    /// file is gone when it is no longer there.
    func openDownloadedFile(at url: URL, in destination: DownloadDestination) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            BrowserNoticeCenter.shared.post(
                .failure(String(localized: "Crest can’t find this file. It may have been moved or deleted.")))
            return
        }
        destination.send(url, to: MobileBrowserFilePresenter(dialogPresenter: self, temporaryDirectoryURL: nil))
    }

    func exportDocument(
        _ data: Data,
        filename: String,
        to destination: DownloadDestination
    ) async throws {
        let directoryURL = try await Task.detached(priority: .userInitiated) {
            let directoryURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("CrestPageExports", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
            try data.write(
                to: directoryURL.appendingPathComponent(filename),
                options: .atomic
            )
            return directoryURL
        }.value
        let fileURL = directoryURL.appendingPathComponent(filename)
        destination.send(
            fileURL, to: MobileBrowserFilePresenter(dialogPresenter: self, temporaryDirectoryURL: directoryURL))
    }

    func presentError(title: LocalizedStringResource, message: String) {
        let alert = UIAlertController(
            title: String(localized: title),
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default))
        present(alert, fallback: {})
    }

    private func present(
        _ alert: UIAlertController,
        dismissal: BrowserPromptDismissal? = nil,
        fallback: @escaping @MainActor @Sendable () -> Void
    ) {
        guard let presenter = topViewController else {
            fallback()
            return
        }
        dismissal?.attach { [weak alert] in
            alert?.presentingViewController?.dismiss(animated: true)
        }
        presenter.present(alert, animated: true)
    }

    /// Presents `viewController` over the top view controller, or calls
    /// `fallback` when there is none to present it over.
    func present(
        _ viewController: UIViewController,
        fallback: @escaping @MainActor @Sendable () -> Void
    ) {
        present(viewController, from: nil, fallback: fallback)
    }

    /// Presents `viewController` over the top view controller, or calls
    /// `fallback` when there is none to present it over. Where it shows as a
    /// popover, it points at `source`, a frame in the window, or floats at the
    /// bottom of the window without one.
    func present(
        _ viewController: UIViewController,
        from source: CGRect?,
        fallback: @escaping @MainActor @Sendable () -> Void
    ) {
        guard let presenter = topViewController else {
            fallback()
            return
        }
        if let popover = viewController.popoverPresentationController {
            popover.sourceView = presenter.view
            if let source {
                popover.sourceRect = presenter.view.convert(source, from: nil)
                popover.permittedArrowDirections = .any
            } else {
                popover.sourceRect = CGRect(
                    x: presenter.view.bounds.midX,
                    y: presenter.view.bounds.maxY,
                    width: 1,
                    height: 1
                )
                popover.permittedArrowDirections = []
            }
        }
        presenter.present(viewController, animated: true)
    }

    /// The page's server as a dialog names it, which the core formats: its
    /// host, with the port only when it is not the scheme's default.
    private static func sourceLabel(for request: URLRequest) -> String {
        guard let url = request.url, let host = url.host(), !host.isEmpty else {
            return ProductIdentity.name
        }
        guard let port = url.port else { return host }
        return AuthenticationSource.label(
            host: host, port: port, scheme: url.scheme, emptyHostLabel: ProductIdentity.name)
    }
}

/// Resumes an alert's continuation once, with whichever answer comes first:
/// one of its actions, or its question's dismissal.
@MainActor
private final class AlertAnswer<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Value) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
