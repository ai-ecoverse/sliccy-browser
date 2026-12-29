import XCTest

@testable import Crest

/// When Sliccy Browser counts its link to Sliccy as connected, and how long it
/// waits before it dials again. Each connection is one end of a socket pair
/// whose other end plays Sliccy, and waits pass only as the test moves its
/// clock.
@MainActor
final class DevToolsLauncherLinkTests: XCTestCase {
    // MARK: - Variables

    private let clock = ManualClock()
    private let browser = PagelessBrowser()
    private let launcher = Launcher()
    private var link: DevToolsLauncherLink!

    // MARK: - Actions - Lifecycle

    override func setUp() async throws {
        link = DevToolsLauncherLink(
            browser: browser, clock: clock,
            dialer: { [launcher] () throws(DevToolsLauncherSocket.Failure) in try launcher.answer() }, released: {})
    }

    override func tearDown() async throws {
        link.stop()
        link = nil
        launcher.hangUp()
    }

    // MARK: - Tests

    func testALauncherThatHangsUpAtOnceIsRefusedAndDialedAgainAfterThirtySeconds() async throws {
        link.start()
        try await waitUntil("the connection to be on trial") { clock.waits == [.seconds(2)] }
        XCTAssertNotEqual(link.status, .connected)

        launcher.hangUp()
        try await waitUntil("the refusal") { link.status == .refused }
        try await waitUntil("the long wait") { clock.waits == [.seconds(30)] }
        XCTAssertEqual(launcher.dials, 1)

        clock.advance(by: .seconds(30))
        try await waitUntil("the next dial") { launcher.dials == 2 }
    }

    func testALauncherGoneBeforeItsIdentityIsKnownIsRefusedToo() async throws {
        launcher.failure = .hungUp
        link.start()
        try await waitUntil("the long wait") { clock.waits == [.seconds(30)] }
        XCTAssertEqual(link.status, .refused)
    }

    func testAConnectionThatLastsCountsAndIsDialedAgainAtOnceWhenItEnds() async throws {
        link.start()
        try await waitUntil("the connection to be on trial") { clock.waits == [.seconds(2)] }
        clock.advance(by: .seconds(2))
        try await waitUntil("the connection to count") { link.status == .connected }

        launcher.failure = .absent
        launcher.hangUp()
        try await waitUntil("the next dial, and the short wait after it") { clock.waits == [.seconds(1)] }
        XCTAssertEqual(launcher.dials, 2)
        XCTAssertEqual(link.status, .waiting)
    }

    func testALineFromTheLauncherCountsAtOnce() async throws {
        link.start()
        try await waitUntil("the connection to be on trial") { clock.waits == [.seconds(2)] }
        launcher.write(#"{"open":{"channel":7}}"#)
        try await waitUntil("the connection to count") { link.status == .connected }
        XCTAssertTrue(link.servesClients)
        try await waitUntil("the trial to end") { !clock.hasSleeper }
    }

    func testTurningTheLinkOffCancelsTheNextDial() async throws {
        launcher.failure = .hungUp
        link.start()
        try await waitUntil("the long wait") { clock.waits == [.seconds(30)] }

        link.stop()
        try await waitUntil("the wait to be cancelled") { !clock.hasSleeper }
        XCTAssertNil(link.status)

        // The link dials for the new start alone.
        launcher.failure = .absent
        link.start()
        try await waitUntil("the short wait") { clock.waits == [.seconds(1)] }
        XCTAssertEqual(launcher.dials, 2)
    }

    // MARK: - Actions - Waiting

    private func waitUntil(_ event: String, _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !condition() {
            guard ContinuousClock.now < deadline else { return XCTFail("Timed out waiting for \(event)") }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

/// Sliccy's side of the link.
private final class Launcher: @unchecked Sendable {
    // MARK: - Variables

    private let lock = NSLock()
    private var ends: [Int32] = []
    private var dialed = 0
    private var refusal: DevToolsLauncherSocket.Failure?

    /// How often the browser dialed.
    var dials: Int { lock.withLock { dialed } }
    /// What the next dials end in, instead of a connection.
    var failure: DevToolsLauncherSocket.Failure? {
        get { lock.withLock { refusal } }
        set { lock.withLock { refusal = newValue } }
    }

    // MARK: - Actions

    func answer() throws(DevToolsLauncherSocket.Failure) -> DevToolsLauncherSocket {
        let failure = lock.withLock {
            dialed += 1
            return refusal
        }
        if let failure { throw failure }
        var pair: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0 else { throw .system(code: errno) }
        var noSignal: Int32 = 1
        setsockopt(pair[0], SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        lock.withLock { ends.append(pair[1]) }
        return DevToolsLauncherSocket(descriptor: pair[0])
    }

    func write(_ line: String) {
        guard let end = lock.withLock({ ends.last }) else { return XCTFail("Nothing is connected") }
        let bytes = Array((line + "\n").utf8)
        XCTAssertEqual(Darwin.write(end, bytes, bytes.count), bytes.count)
    }

    func hangUp() {
        let ends = lock.withLock {
            defer { self.ends = [] }
            return self.ends
        }
        for end in ends { Darwin.close(end) }
    }
}

/// A browser with no page to reach.
private final class PagelessBrowser: DevToolsBrowsing {
    let product = "Crest (WebKit)"

    func userAgent() async -> String { "Crest" }
    func targets() -> [DevToolsTarget] { [] }
    func attach(
        _ id: String, events: @escaping @MainActor (DevToolsPageEvent) -> Void
    ) async -> (any DevToolsPageSession)? { nil }
    func openTarget(url: URL, inBackground: Bool) async -> String? { nil }
    func closeTarget(_ id: String) -> Bool { false }
    func activateTarget(_ id: String) -> Bool { false }
    func releaseSessions() {}
}
