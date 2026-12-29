#if SLICCY
    import Foundation

    /// One profile's session cookies, from the moment its store opens until
    /// the profile is erased or the app quits. It first brings back the saved
    /// ones, while the profile's pages wait, and then saves the store's as they
    /// change. Nothing is saved before every cookie is back, so a crash halfway
    /// leaves the file as it was.
    @MainActor
    final class SliccySessionCookieJar {
        // MARK: - Types

        struct Timing {
            /// How long pages wait for the cookies.
            var restoreLimit: Duration = .seconds(5)
            /// How long a new cookie waits for others before it is saved. One
            /// that was replaced or deleted never waits.
            var saveDelay: Duration = .seconds(1)
            /// How often a key the device still locks is tried again.
            var unlockRetry: Duration = .milliseconds(500)
        }

        private enum Phase {
            case restoring
            case open
            case erased
        }

        private typealias Cookies = [SliccySavedCookie.Identity: SliccySavedCookie]

        // MARK: - Variables

        let file: SliccySessionCookieFile
        private let store: any SliccyCookieStore
        private let timing: Timing
        private var phase = Phase.restoring
        private var waiting: [@MainActor () -> Void] = []
        private var waitingToClear: [CheckedContinuation<Void, Never>] = []
        private var restoreLimit: Task<Void, Never>?
        /// The store's session cookies when they were last read.
        private var current: Cookies = [:]
        /// The ones the file holds, or will once its queue gets to them.
        private var saved: Cookies = [:]
        private var pendingSave: Task<Void, Never>?
        /// How many clearings of the store run, during which nothing is saved.
        private var clearings = 0
        /// Counts the clearings, so cookies read before one are never saved
        /// after it.
        private var generation = 0
        private var isReading = false
        private var changedWhileReading = false

        // MARK: - Initializers

        init(file: SliccySessionCookieFile, store: any SliccyCookieStore, timing: Timing = Timing()) {
            self.file = file
            self.store = store
            self.timing = timing
            if file.exists { Task { await restore() } } else { finishRestoring() }
        }

        // MARK: - Actions - Restoring

        /// Runs `load` once the cookies are back or given up on.
        func whenRestored(_ load: @escaping @MainActor () -> Void) {
            switch phase {
            case .restoring: waiting.append(load)
            case .open: load()
            case .erased: break
            }
        }

        private func restore() async {
            limitRestoring()
            while phase == .restoring {
                switch await file.read() {
                case .cookies(let cookies):
                    return await bringBack(cookies)
                case .nothing:
                    return finishRestoring()
                case .locked:
                    // Not yet: nobody can use the app before the first unlock,
                    // so the pages wait and the file stays.
                    restoreLimit?.cancel()
                    try? await Task.sleep(for: timing.unlockRetry)
                    limitRestoring()
                }
            }
        }

        /// Sets each cookie the store has none of its own for.
        private func bringBack(_ cookies: [SliccySavedCookie]) async {
            let present = Set(await store.cookies().map(SliccySavedCookie.Identity.init))
            for cookie in cookies.filter({ !present.contains($0.identity) }).compactMap(\.cookie) {
                guard phase == .restoring else { return }
                await store.set(cookie)
            }
            finishRestoring()
        }

        /// Gives up once the limit is over. The file goes, or a cookie the
        /// site deletes from now on could come back with it.
        private func limitRestoring() {
            guard phase == .restoring else { return }
            restoreLimit = Task { [weak self, timing] in
                try? await Task.sleep(for: timing.restoreLimit)
                guard !Task.isCancelled, let self, phase == .restoring else { return }
                DiagnosticLog.sessionCookies.error(
                    "Saved session cookies weren't back after \(timing.restoreLimit), so pages open without them")
                file.delete()
                finishRestoring()
            }
        }

        private func finishRestoring() {
            guard phase == .restoring else { return }
            restoreLimit?.cancel()
            phase = .open
            store.observe { [weak self] in self?.readCookies() }
            readCookies()
            let loads = waiting
            waiting = []
            for load in loads { load() }
            endWaitingToClear()
        }

        private func endWaitingToClear() {
            for clear in waitingToClear { clear.resume() }
            waitingToClear = []
        }

        // MARK: - Actions - Saving

        /// Reads the store's cookies, again when they change meanwhile.
        private func readCookies() {
            guard phase == .open, clearings == 0 else { return }
            guard !isReading else {
                changedWhileReading = true
                return
            }
            isReading = true
            Task {
                let generation = generation
                let cookies = await store.cookies()
                isReading = false
                if generation == self.generation { note(cookies) }
                if changedWhileReading || generation != self.generation {
                    changedWhileReading = false
                    readCookies()
                }
            }
        }

        /// Saves at once when a saved cookie was replaced or deleted, so
        /// signing out sticks, and shortly after when there are only new ones.
        private func note(_ cookies: [HTTPCookie]) {
            guard phase == .open, clearings == 0 else { return }
            current = Cookies(
                cookies.compactMap(SliccySavedCookie.init).map { ($0.identity, $0) }, uniquingKeysWith: { $1 })
            if saved.contains(where: { current[$0.key]?.content != $0.value.content }) || (saved.isEmpty && file.exists)
            {
                save()
            } else if current.count != saved.count, pendingSave == nil {
                pendingSave = Task { [weak self, timing] in
                    try? await Task.sleep(for: timing.saveDelay)
                    guard !Task.isCancelled else { return }
                    self?.save()
                }
            }
        }

        private func save() {
            pendingSave?.cancel()
            pendingSave = nil
            saved = current
            file.replace(with: Array(current.values)) { [weak self] in
                Task { @MainActor in self?.saved = [:] }
            }
        }

        /// Saves what still waits, as the app quits or goes to the background.
        func flush() {
            if pendingSave != nil { save() }
            file.settle()
        }

        // MARK: - Actions - Clearing

        /// Deletes the file, runs `clear`, and then saves what it left in the
        /// store.
        func clearing<Answer>(_ clear: @MainActor () async -> Answer) async -> Answer {
            if phase == .restoring { await withCheckedContinuation { waitingToClear.append($0) } }
            clearings += 1
            generation += 1
            discard()
            file.delete()
            let answer = await clear()
            clearings -= 1
            readCookies()
            return answer
        }

        /// The profile is being erased: its cookies and their key go, and the
        /// store with them.
        func erase() {
            phase = .erased
            restoreLimit?.cancel()
            waiting = []
            store.observe(nil)
            discard()
            file.deleteWithKey()
            endWaitingToClear()
        }

        private func discard() {
            pendingSave?.cancel()
            pendingSave = nil
            current = [:]
            saved = [:]
        }
    }
#endif
