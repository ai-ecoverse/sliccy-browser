import Observation
import UIKit

/// Whether this device's display folds, once the system has said so. It says
/// so only once a window is up, so Crest keeps which model folds and the next
/// start is right from its first frame.
@Observable
@MainActor
final class MobileFoldingDevice {
    // MARK: - Static Variables

    static let shared = MobileFoldingDevice()

    private static let foldingModelKey = "crest.device.folding-model"

    /// The model of this device, as the system calls it.
    private static var model: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    // MARK: - Variables

    private(set) var folds: Bool

    /// Whether the system draws buttons of Crest's outside a wide window's own
    /// room, which the window's layout then places as a column of their own:
    /// beside the window of a display that folds, and on visionOS in the
    /// toolbar it hangs under every window.
    var hasSystemColumn: Bool {
        #if os(visionOS)
            true
        #else
            folds
        #endif
    }

    // MARK: - Initializers

    /// A backup may bring the answer over from another device, whose model it
    /// then names.
    private init() {
        folds = UserDefaults.standard.string(forKey: Self.foldingModelKey) == Self.model
    }

    // MARK: - Actions

    /// Keeps that the display folds, and tells `core` of the column of buttons
    /// the system then draws beside a wide window. A window that has not been
    /// measured yet can't say, so this never takes the answer back. Each core
    /// hears it, since setup's copy of the browser runs on one of its own.
    func note(folds: Bool, core: CrestCore?) {
        guard folds else { return }
        if !self.folds {
            self.folds = true
            UserDefaults.standard.set(Self.model, forKey: Self.foldingModelKey)
        }
        _ = try? core?.send(AdoptTouchLayout(hasSystemColumn: true))
    }
}
