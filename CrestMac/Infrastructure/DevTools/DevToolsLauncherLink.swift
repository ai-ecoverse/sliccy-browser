import Darwin
import Foundation
import Observation
import Security

// MARK: - Types

/// What Sliccy, the launcher, says to the browser over its socket, one JSON
/// object per line. Each DevTools client the launcher serves is one channel,
/// which the launcher numbers.
enum DevToolsLauncherCommand: Codable, Sendable {
    /// A client connected to the launcher as `channel`.
    case open(channel: Int)
    /// The client of `channel` sent `text`, one DevTools protocol message.
    case message(channel: Int, text: String)
    /// The client of `channel` went.
    case close(channel: Int)
}

/// What the browser says to the launcher.
enum DevToolsLauncherReport: Codable, Sendable {
    /// The browser's first line: the link's revision, and what
    /// `Browser.getVersion` and `/json/version` name.
    case hello(version: Int, product: String, userAgent: String, protocolVersion: String)
    /// The browser answers the client of `channel` with `text`, one DevTools
    /// protocol message: a reply or an event.
    case message(channel: Int, text: String)
    /// The browser ended `channel`, or refused to open it.
    case closed(channel: Int)
}

/// The DevTools link between Sliccy Browser and Sliccy, its launcher on this
/// Mac. The launcher listens on a Unix domain socket in the app group the two
/// apps share and serves the DevTools protocol to programs on this Mac, such
/// as `playwright-cli`; the browser dials it while the person leaves the link
/// on, and answers each client the launcher passes on with a `DevToolsClient`
/// of its own, over the same browser the port shows. The browser opens no
/// port for the link, and turning it off ends every client at once.
///
/// Only a build entitled to the app group offers the link, so Crest's own
/// builds never do.
@Observable
@MainActor
final class DevToolsLauncherLink {
    // MARK: - Types

    /// Tries the launcher once. It may block, so it runs off the main actor.
    typealias Dialer = @Sendable () throws(DevToolsLauncherSocket.Failure) -> DevToolsLauncherSocket

    /// Where the link stands, while it is on.
    struct Status: Equatable, Sendable {
        static let waiting = Self(message: "Waiting for Sliccy to open.")
        static let connected = Self(message: "Connected to Sliccy.")
        static let refused = Self(message: "Sliccy ended the connection. Crest keeps trying.")
        static let impostor = Self(message: "Something other than Sliccy answered. Crest keeps trying.")

        let message: LocalizedStringResource
    }

    // MARK: - Static Variables

    /// The app group Sliccy Browser and Sliccy share.
    static let applicationGroup = "S8LB56P782.ai.sliccy"
    /// The launcher's socket, in the group's container.
    static let socketName = "cdp.sock"
    /// What the program listening there must be: Sliccy, signed by its team.
    static let launcherRequirement =
        #"anchor apple generic and certificate leaf[subject.OU] = "S8LB56P782" and identifier "ai.sliccy.mac""#
    /// What Sliccy posts when it starts listening, so the browser dials at
    /// once instead of at its next try.
    static let listeningNotification = Notification.Name("ai.sliccy.mac.devtools-link.listening")
    /// The link's revision. A launcher that doesn't speak it hangs up.
    static let version = 1
    /// The most clients the launcher may pass on at once.
    static let maximumChannels = 32
    /// How long the browser waits between tries, doubling to the longest.
    private static let firstRetry: Duration = .seconds(1)
    private static let longestRetry: Duration = .seconds(30)
    /// How long a connection must last before it counts. Sliccy says nothing
    /// when it takes one, and hangs up at once on a browser it won't talk to.
    private static let settlingTime: Duration = .seconds(2)
    /// How often a client hears which pages opened, closed or changed, as the
    /// port's clients do.
    private static let refreshInterval: Duration = .seconds(1)

    // MARK: - Variables

    /// Where the link stands, or nil while it is off.
    private(set) var status: Status?
    var isOn: Bool { status != nil }
    /// Whether a client the launcher passed on is attached now.
    var servesClients: Bool { !clients.isEmpty }

    @ObservationIgnored private unowned let browser: any DevToolsBrowsing
    @ObservationIgnored private let dialer: Dialer
    /// What the waits between tries, and for a connection to count, go by.
    @ObservationIgnored private let clock: any Clock<Duration>
    /// Runs once the link's clients are gone, so the browser can take the
    /// sessions' runtime out of its pages when nothing else holds them.
    @ObservationIgnored private let released: @MainActor () -> Void
    @ObservationIgnored private var socket: DevToolsLauncherSocket?
    @ObservationIgnored private var clients: [Int: DevToolsClient] = [:]
    @ObservationIgnored private var dialing: Task<Void, Never>?
    /// Runs until the connection counts, or nil once it does.
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var listening: (any NSObjectProtocol)?

    // MARK: - Initializers

    init(
        browser: any DevToolsBrowsing, clock: any Clock<Duration>, dialer: @escaping Dialer,
        released: @escaping @MainActor () -> Void
    ) {
        self.browser = browser
        self.clock = clock
        self.dialer = dialer
        self.released = released
    }

    /// The link for `browser`, or nil when this build isn't entitled to the
    /// app group or its socket's path is too long for one.
    convenience init?(browser: any DevToolsBrowsing, released: @escaping @MainActor () -> Void) {
        guard Self.isEntitled,
            let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.applicationGroup)
        else { return nil }
        let path = container.appendingPathComponent(Self.socketName, isDirectory: false).path
        guard path.utf8.count < MemoryLayout.size(ofValue: sockaddr_un().sun_path) else { return nil }
        let requirement = Self.launcherRequirement
        self.init(
            browser: browser, clock: ContinuousClock(),
            dialer: { () throws(DevToolsLauncherSocket.Failure) in
                try DevToolsLauncherSocket.connect(to: path, requirement: requirement)
            }, released: released)
    }

    /// Whether this process is entitled to the app group, as its signature
    /// says.
    private static var isEntitled: Bool {
        guard let task = SecTaskCreateFromSelf(nil),
            let groups = SecTaskCopyValueForEntitlement(
                task, "com.apple.security.application-groups" as CFString, nil) as? [String]
        else { return false }
        return groups.contains(applicationGroup)
    }

    // MARK: - Actions - Lifecycle

    /// Starts dialing as Crest launches, when the person left the link on or
    /// never turned it off.
    func openAtLaunch() {
        guard Self.launchChoice.opensAtLaunch else { return }
        start()
    }

    /// Turns the link on or off, and remembers the choice for later launches.
    func setOn(_ isOn: Bool) {
        Self.launchChoice.remember(isOn)
        if isOn { start() } else { stop() }
    }

    private static var launchChoice: DevToolsLaunchChoice {
        DevToolsLaunchChoice(key: DevToolsLaunchChoice.launcherLinkKey)
    }

    func start() {
        guard status == nil else { return }
        status = .waiting
        listening = DistributedNotificationCenter.default().addObserver(
            forName: Self.listeningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.dialNow() }
        }
        dial()
    }

    func stop() {
        status = nil
        if let listening { DistributedNotificationCenter.default().removeObserver(listening) }
        listening = nil
        dialing?.cancel()
        dialing = nil
        settling?.cancel()
        settling = nil
        let socket = socket
        self.socket = nil
        socket?.close()
        endClients()
    }

    // MARK: - Actions - Dialing

    /// Tries the launcher until it answers, waiting longer after each miss.
    /// With `delay`, the first try waits too.
    private func dial(after delay: Duration? = nil) {
        guard dialing == nil, socket == nil, isOn else { return }
        dialing = Task { [weak self, dialer, clock] in
            if let delay { try? await clock.sleep(for: delay) }
            var wait = Self.firstRetry
            while !Task.isCancelled {
                let attempt = await Task.detached {
                    Result { () throws(DevToolsLauncherSocket.Failure) in try dialer() }
                }.value
                guard let self, !Task.isCancelled else {
                    if case .success(let socket) = attempt { socket.close() }
                    return
                }
                switch attempt {
                case .success(let socket):
                    let userAgent = await browser.userAgent()
                    guard !Task.isCancelled else {
                        socket.close()
                        return
                    }
                    dialing = nil
                    connected(socket, userAgent: userAgent)
                    return
                case .failure(.impostor):
                    status = .impostor
                    wait = Self.longestRetry
                case .failure(.hungUp):
                    refused()
                    wait = Self.longestRetry
                case .failure:
                    status = .waiting
                }
                try? await clock.sleep(for: wait)
                wait = min(wait * 2, Self.longestRetry)
            }
        }
    }

    /// Dials at once, when Sliccy says it started listening.
    private func dialNow() {
        guard socket == nil else { return }
        dialing?.cancel()
        dialing = nil
        dial()
    }

    private func connected(_ socket: DevToolsLauncherSocket, userAgent: String) {
        self.socket = socket
        settling = Task { [weak self, clock] in
            try? await clock.sleep(for: Self.settlingTime)
            guard !Task.isCancelled else { return }
            self?.settled()
        }
        socket.open { [weak self] line in
            // In the order the lines arrived.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.take(line, from: socket) } }
        } ended: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.dropped(socket) } }
        }
        send(
            .hello(
                version: Self.version, product: browser.product, userAgent: userAgent,
                protocolVersion: DevToolsServer.protocolVersion), on: socket)
        startRefreshing()
    }

    /// The launcher took the connection, as it kept it or sent a line.
    private func settled() {
        guard settling != nil else { return }
        settling?.cancel()
        settling = nil
        status = .connected
    }

    /// The launcher went, or broke the link: its clients end, and the browser
    /// waits for it again. One that hung up at once would do so again, so the
    /// browser gives it the longest wait.
    private func dropped(_ socket: DevToolsLauncherSocket) {
        guard self.socket === socket else { return }
        self.socket = nil
        socket.close()
        endClients()
        let wasRefused = settling != nil
        settling?.cancel()
        settling = nil
        guard isOn else { return }
        guard wasRefused else {
            status = .waiting
            dial()
            return
        }
        refused()
        dial(after: Self.longestRetry)
    }

    /// The launcher hung up at once, which the log says once however often it
    /// happens in a row.
    private func refused() {
        if status != .refused {
            DiagnosticLog.devTools.error("Sliccy hung up right after the link connected")
        }
        status = .refused
    }

    // MARK: - Actions - Channels

    private func take(_ line: Data, from socket: DevToolsLauncherSocket) {
        guard self.socket === socket else { return }
        guard let command = try? JSONDecoder().decode(DevToolsLauncherCommand.self, from: line) else {
            dropped(socket)
            return
        }
        settled()
        switch command {
        case .open(let channel):
            guard clients[channel] == nil, clients.count < Self.maximumChannels else {
                send(.closed(channel: channel), on: socket)
                return
            }
            clients[channel] = DevToolsClient(browser: browser) { [weak self] text in
                self?.send(.message(channel: channel, text: text), on: socket)
            }
        case .message(let channel, let text):
            clients[channel]?.receive(text)
        case .close(let channel):
            clients.removeValue(forKey: channel)?.disconnect()
            if clients.isEmpty { released() }
        }
    }

    private func send(_ report: DevToolsLauncherReport, on socket: DevToolsLauncherSocket) {
        guard self.socket === socket, let line = try? JSONEncoder().encode(report) else { return }
        socket.send(line)
    }

    private func endClients() {
        refresh?.cancel()
        refresh = nil
        guard !clients.isEmpty else { return }
        for client in clients.values { client.disconnect() }
        clients = [:]
        released()
    }

    private func startRefreshing() {
        refresh?.cancel()
        refresh = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.refreshInterval)
                guard let self else { return }
                for client in clients.values { client.refreshTargets() }
            }
        }
    }
}
