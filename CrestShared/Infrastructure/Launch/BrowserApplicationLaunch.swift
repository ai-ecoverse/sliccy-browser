import Foundation
import Observation

/// One launch of the application: the core opens its library, and the
/// application is built over it. The library opens on a thread of its own
/// while the launch waits for it, so an ordinary launch finishes before it
/// returns. A library that takes longer, as when an update moves a large one
/// into new files, leaves the launch preparing, which the platform shows
/// until `launched` hears the application.
@Observable @MainActor
final class BrowserApplicationLaunch<Value> {
    // MARK: - Types

    /// The library's answer, handed from the thread that opened it.
    private final class Opening: @unchecked Sendable {
        /// Written once before `finished` signals and read only after it.
        var result: Result<CrestCore.Opened, any Error>?
        let finished = DispatchSemaphore(value: 0)
    }

    // MARK: - Static Variables

    /// How long a launch waits for its library with nothing on screen.
    private static var ordinaryPatience: TimeInterval { 1 }
    /// The main thread's stack size. The core's work on the library has always
    /// run on it, and another thread's default is a sixteenth of that.
    private static var stackSize: Int { 8 * 1024 * 1024 }

    // MARK: - Variables

    private(set) var value: Value?
    private(set) var failure: BrowserSessionStartupFailure?
    private(set) var recoveryError: String?
    /// The library this launch stopped waiting for, until it opens.
    private var opening: Opening?
    /// Whether the library is still opening.
    var isPreparing: Bool { opening != nil }
    /// Hears the application when the launch finishes after `init` returned.
    @ObservationIgnored var launched: ((Value) -> Void)?
    private let patience: TimeInterval
    private let open: @Sendable () throws -> CrestCore.Opened
    private let build: (CrestCore.Opened) throws -> Value

    // MARK: - Initializers

    /// Opens the library with `open`, waiting for up to `patience`, and builds
    /// the application over it with `build`. A retry runs both again.
    init(
        patience: TimeInterval? = nil, opening open: @escaping @Sendable () throws -> CrestCore.Opened,
        building build: @escaping (CrestCore.Opened) throws -> Value
    ) {
        self.patience = patience ?? Self.ordinaryPatience
        self.open = open
        self.build = build
        retry()
    }

    // MARK: - Actions - Launch

    func retry() {
        guard value == nil, !isPreparing else { return }
        let opening = Opening()
        let open = open
        let thread = Thread {
            opening.result = Result { try open() }
            opening.finished.signal()
            // A launch that stopped waiting builds the application on its own
            // turn; one that did not has already taken the answer.
            Task { @MainActor in
                guard self.opening === opening else { return }
                self.finish(opening)
            }
        }
        thread.name = "Crest library"
        thread.qualityOfService = .userInteractive
        thread.stackSize = Self.stackSize
        thread.start()
        if opening.finished.wait(timeout: .now() + patience) == .success {
            finish(opening)
        } else {
            failure = nil
            recoveryError = nil
            self.opening = opening
        }
    }

    func restore() {
        guard value == nil, let failure else { return }
        do {
            try failure.restore()
            recoveryError = nil
            retry()
        } catch {
            recoveryError = String(
                localized: "The checkpoint could not be restored. Your original files have been preserved.")
        }
    }

    /// Builds the application over the library `opening` answered with, or
    /// keeps why it could not.
    private func finish(_ opening: Opening) {
        guard let result = opening.result else { return }
        self.opening = nil
        do {
            let value = try build(result.get())
            self.value = value
            failure = nil
            recoveryError = nil
            launched?(value)
        } catch {
            failure =
                error as? BrowserSessionStartupFailure
                ?? BrowserSessionStartupFailure(storageDirectory: nil, underlying: error)
        }
    }
}
