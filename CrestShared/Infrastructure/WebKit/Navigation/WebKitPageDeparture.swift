import Foundation

/// A page's leave for an address on another site, which its document may
/// question. WebKit opens such an address in a new process and never runs the
/// old document's beforeunload handlers, so Crest runs them first. WebKit runs
/// them itself for an address of the document's own origin.
@MainActor
final class WebKitPageDeparture {
    // MARK: - Types

    enum Answer {
        /// Nothing on the page objects, or the person chose to leave.
        case leave
        /// The person kept the page as it is.
        case stay
        /// Another navigation replaced the one that asked, or the page closed.
        case withdrawn
    }

    private enum State {
        case staying
        /// The person agreed to go, and the navigation has yet to begin.
        case agreed
        /// The navigation they agreed to runs. Its redirects ask nothing more.
        case leaving
    }

    // MARK: - Variables

    private var state = State.staying
    /// Where the document on screen came from. WebKit's own `url` already
    /// names the address the page heads to.
    private var documentURL: URL?
    private var isAsking = false
    private var waiting: (@MainActor (Answer) -> Void)?
    /// Whether the person just agreed to go, so WebKit's own question about
    /// the same navigation is already answered.
    var hasAgreed: Bool { state == .agreed }

    // MARK: - Actions - Asking

    /// Answers whether the document may be left for `destination`, once its
    /// handlers and, where they object, the person have spoken.
    func ask(
        to destination: URL?, through engine: BrowserWebKitPageEngine, answer: @escaping @MainActor (Answer) -> Void
    ) {
        withdraw()
        guard state != .leaving else { return answer(.leave) }
        state = .staying
        guard leavesOrigin(for: destination) else { return answer(.leave) }
        waiting = answer
        // The document answers one question for whichever navigation is latest.
        guard !isAsking else { return }
        isAsking = true
        engine.prepareToClose(navigating: true) { [self] leaves in
            isAsking = false
            guard let waiting else { return }
            self.waiting = nil
            waiting(leaves ? .leave : .stay)
        }
    }

    /// Answers the navigation that waits, if one does, without leaving.
    func withdraw() {
        let answer = waiting
        waiting = nil
        answer?(.withdrawn)
    }

    private func leavesOrigin(for destination: URL?) -> Bool {
        guard let documentURL, let destination else { return false }
        return documentURL.scheme != destination.scheme || documentURL.host() != destination.host()
            || documentURL.port != destination.port
    }

    // MARK: - Actions - Navigation

    /// The person chose to leave when the document objected.
    func agree() { state = .agreed }

    func navigationStarted() {
        if state == .agreed { state = .leaving }
    }

    func navigationFailed() { state = .staying }

    func documentCommitted(at url: URL?) {
        state = .staying
        documentURL = url
    }
}
