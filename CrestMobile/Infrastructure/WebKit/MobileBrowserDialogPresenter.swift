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
    static var windowInUse: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.filter { $0.activationState == .foregroundActive }.compactMap(\.keyWindow).first
            ?? scenes.compactMap(\.keyWindow).first
    }

    // MARK: - Variables

    private weak var view: UIView?
    private let anchor: MobileWindowAnchor?

    var window: UIWindow? { view?.window ?? anchor?.window ?? Self.windowInUse }

    /// The view controller nothing covers in the window, or nil without a
    /// window to show anything over.
    var topViewController: UIViewController? { Self.topViewController(in: window) }

    // MARK: - Initializers

    init(for view: UIView? = nil, in anchor: MobileWindowAnchor?) {
        self.view = view
        self.anchor = anchor
    }

    // MARK: - Actions - Windows

    /// The view controller nothing covers in `window`, or nil without one. One
    /// already on its way out covers nothing.
    static func topViewController(in window: UIWindow?) -> UIViewController? {
        var current = window?.rootViewController
        while let presented = current?.presentedViewController, !presented.isBeingDismissed { current = presented }
        return current
    }

    // MARK: - Actions - Prompts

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
        fallback: @escaping @MainActor @Sendable () -> Void
    ) {
        guard let presenter = topViewController else {
            fallback()
            return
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
}
