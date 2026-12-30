import Foundation
import GameController

/// Whether a hardware keyboard is attached to the iPhone or iPad, which the
/// controls that show keys follow.
@Observable
@MainActor
final class MobileHardwareKeyboard {
    // MARK: - Static Variables

    static let shared = MobileHardwareKeyboard()

    // MARK: - Variables

    private(set) var isAttached = false
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    // MARK: - Initializers

    private init() {}

    // MARK: - Actions

    /// Starts the system's watch for hardware keyboards, which reports one
    /// only a moment after the app first asks.
    func watch() {
        guard observers.isEmpty else { return }
        observers = [Notification.Name.GCKeyboardDidConnect, .GCKeyboardDidDisconnect].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Read once the system has taken the change in.
                Task { @MainActor in self?.refresh() }
            }
        }
        refresh()
    }

    private func refresh() {
        let isAttached = GCKeyboard.coalesced != nil
        if self.isAttached != isAttached { self.isAttached = isAttached }
    }
}
