import Foundation
import Synchronization

/// The changes a page's watch on a folder hears: those other apps make
/// through file coordination, which the folder's presenter reports, and those
/// the page makes itself, as the hostfs protocol sends them back. A watch
/// asks for what came after the last batch it saw, and waits for the next
/// one, or a ping once a while passes with none, since a page can't be sent
/// anything it didn't ask for.
final class BrowserFolderChanges: NSObject, NSFilePresenter, @unchecked Sendable {
    // MARK: - Types

    /// One line of the protocol's watch stream.
    struct Event: Encodable, Sendable {
        var paths: [String]?
        var all: Bool?
        var ping: Int?
    }

    /// What a watch gets: the changes after the cursor it gave, and the cursor
    /// to give next.
    struct Batch: Encodable, Sendable {
        let cursor: Int
        let events: [Event]
    }

    private struct Waiter {
        let cursor: Int
        let continuation: CheckedContinuation<Batch?, Never>
    }

    private struct State {
        /// The paths of each change kept, numbered from `first`.
        var kept: [[String]?] = []
        var first = 1
        var waiters: [UUID: Waiter] = [:]
        var isClosed = false

        var latest: Int { first + kept.count - 1 }

        /// The changes after `cursor`, as one event: every path, or `all`
        /// when there are too many, when one of them was `all`, or when some
        /// were dropped before the watch asked.
        func batch(after cursor: Int) -> Batch? {
            guard cursor < latest else { return nil }
            guard cursor + 1 >= first else { return Batch(cursor: latest, events: [Event(all: true)]) }
            var paths: [String] = []
            for change in kept[(cursor + 1 - first)...] {
                guard let change else { return Batch(cursor: latest, events: [Event(all: true)]) }
                paths.append(contentsOf: change)
            }
            let unique = Array(Set(paths))
            guard unique.count <= BrowserFolderChanges.mostPaths else {
                return Batch(cursor: latest, events: [Event(all: true)])
            }
            return Batch(cursor: latest, events: [Event(paths: unique)])
        }
    }

    // MARK: - Static Variables

    /// Past this many paths a batch says only that everything may have changed.
    static let mostPaths = 256
    /// How many changes are kept for a watch that hasn't asked yet.
    private static let mostKept = 512
    /// How long a watch waits before it gets a ping, well inside the
    /// kernel's 45 s of silence before it reconnects.
    private static let pingAfter: Duration = .seconds(15)

    // MARK: - Variables

    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    /// The folder's real path, and the path it was handed over as, which
    /// may differ by a link such as `/var`.
    private let roots: [String]
    private let state = Mutex(State())

    // MARK: - Initializers

    init(url: URL, root: String) {
        presentedItemURL = url
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        presentedItemOperationQueue = queue
        roots = Array(Set([root, url.standardizedFileURL.path(percentEncoded: false)]))
            .map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
        super.init()
        NSFileCoordinator.addFilePresenter(self)
    }

    // MARK: - Actions - Watching

    /// The changes after `cursor`, waiting for some when there are none yet,
    /// or nil once the folder closed. Without a cursor, the watch is just
    /// opening, and gets the one to start from.
    func next(after cursor: Int?) async -> Batch? {
        let id = UUID()
        let batch: Batch? = await withCheckedContinuation { continuation in
            let answer: Batch?? = state.withLock { state in
                guard !state.isClosed else { return .some(nil) }
                guard let cursor else { return .some(Batch(cursor: state.latest, events: [])) }
                if let batch = state.batch(after: cursor) { return .some(batch) }
                state.waiters[id] = Waiter(cursor: cursor, continuation: continuation)
                return .none
            }
            if let answer {
                continuation.resume(returning: answer)
                return
            }
            Task { [weak self] in
                try? await Task.sleep(for: Self.pingAfter)
                self?.ping(id)
            }
        }
        return batch
    }

    /// Stops hearing changes, and ends every watch.
    func close() {
        NSFileCoordinator.removeFilePresenter(self)
        let waiters = state.withLock { state in
            state.isClosed = true
            defer { state.waiters.removeAll() }
            return Array(state.waiters.values)
        }
        for waiter in waiters { waiter.continuation.resume(returning: nil) }
    }

    // MARK: - Actions - Presenting

    func presentedSubitemDidChange(at url: URL) {
        record(url)
    }

    func presentedSubitemDidAppear(at url: URL) {
        record(url)
    }

    func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) {
        record(oldURL, newURL)
    }

    func accommodatePresentedSubitemDeletion(at url: URL, completionHandler: @escaping @Sendable (Error?) -> Void) {
        record(url)
        completionHandler(nil)
    }

    func presentedItemDidChange() {
        record(nil)
    }

    func presentedItemDidMove(to newURL: URL) {
        record(nil)
    }

    func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable (Error?) -> Void) {
        record(nil)
        completionHandler(nil)
    }

    // MARK: - Mutators

    /// Records that `paths`, each relative to the folder, changed, with the
    /// folder each is in.
    func changed(_ paths: [BrowserFolderPath]) {
        append(paths.flatMap { [$0.relative, $0.parent.relative] })
    }

    /// Records a change other apps made to `urls`, or to the whole folder for
    /// nil or for a place outside it.
    private func record(_ urls: URL?...) {
        var paths: [String] = []
        for url in urls {
            guard let path = url.flatMap(relative) else { return append(nil) }
            let parent = path.split(separator: "/").dropLast().joined(separator: "/")
            paths.append(contentsOf: [path, parent])
        }
        append(paths)
    }

    private func relative(_ url: URL) -> String? {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        for root in roots + roots.map({ "/private" + $0 }) {
            if path == root { return "" }
            if path.hasPrefix(root + "/") { return String(path.dropFirst(root.count + 1)) }
        }
        return nil
    }

    /// Keeps one change, nil for everything, and answers the watches waiting.
    private func append(_ paths: [String]?) {
        let answered: [(Waiter, Batch)] = state.withLock { state in
            guard !state.isClosed else { return [] }
            state.kept.append(paths)
            if state.kept.count > Self.mostKept {
                state.kept.removeFirst()
                state.first += 1
            }
            var answered: [(Waiter, Batch)] = []
            for (id, waiter) in state.waiters {
                guard let batch = state.batch(after: waiter.cursor) else { continue }
                state.waiters[id] = nil
                answered.append((waiter, batch))
            }
            return answered
        }
        for (waiter, batch) in answered { waiter.continuation.resume(returning: batch) }
    }

    /// Answers the watch `id` with a ping, unless a change answered it first.
    private func ping(_ id: UUID) {
        let waiter = state.withLock { state in state.waiters.removeValue(forKey: id) }
        guard let waiter else { return }
        waiter.continuation.resume(returning: Batch(cursor: waiter.cursor, events: [Event(ping: 1)]))
    }
}
