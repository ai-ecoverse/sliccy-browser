import CoreFoundation

/// The frame the app is building, as Core Animation commits it to the
/// screen: work that waits for it starts only once what the app changed so
/// far is on its way to the display.
@MainActor
enum BrowserNextFrameCommit {
    // MARK: - Static Variables

    /// The order of an observer that runs just after Core Animation's own,
    /// which commits the frame as the main run loop is about to wait.
    private static var order: CFIndex { 2_000_001 }

    // MARK: - Actions - Waiting

    /// Returns once Core Animation has committed the frame the app is
    /// building, on a later turn of the main run loop.
    static func wait() async {
        await withCheckedContinuation { continuation in
            let observer = CFRunLoopObserverCreateWithHandler(
                nil, CFRunLoopActivity.beforeWaiting.rawValue, false, order
            ) { _, _ in
                continuation.resume()
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
    }
}
