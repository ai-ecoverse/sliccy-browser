@testable import Crest

extension WebKitShellHost {
    // MARK: - Static Variables

    /// The host of every window a test opens. The app keeps its host until it
    /// quits, and a window that just closed still asks it once more, so a
    /// host that ends with its test ends too early.
    static let forTests = WebKitShellHost()
}
