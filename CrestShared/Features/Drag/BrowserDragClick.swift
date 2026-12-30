import Foundation

/// The click a drag ends with, which must not run what it ends over. It comes
/// as the pointer lets go, in the same turn, so the next click runs however
/// soon it follows.
@MainActor
final class BrowserDragClick {
    // MARK: - Static Variables

    /// How long the click may take to come where the release is not heard, as
    /// for a drag put back with the pointer still down.
    private static let wait: Duration = .milliseconds(250)

    // MARK: - Variables

    private(set) var isIgnored = false
    private var task: Task<Void, Never>?

    // MARK: - Actions - Ignoring

    /// A drag is over, and the click it ends with runs nothing.
    func ignore() {
        isIgnored = true
        heed { try? await Task.sleep(for: Self.wait) }
    }

    /// The pointer of a drag let go, so its click comes this turn or never.
    func released() {
        guard isIgnored else { return }
        heed { await Task.yield() }
    }

    /// Lets clicks run again after `wait`.
    private func heed(after wait: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task { @MainActor [weak self] in
            await wait()
            guard !Task.isCancelled else { return }
            self?.isIgnored = false
        }
    }
}
