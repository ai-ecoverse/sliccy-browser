import Foundation

/// A Peek as the tab it opened from shows it: the peeked site's icon, and how
/// far that icon has come over the tab's own.
///
/// The icon moves on the spring that carries the Peek's card, from the moment
/// the card is let go. A Peek closed before its card came to rest turns back
/// from where the icon stands, at the speed it moves, so it never jumps.
struct BrowserTabPeek: Equatable {
    // MARK: - Variables

    let requestID: UUID
    /// The peeked site's icon, once it is known.
    var icon: FaviconAssets.Image?
    /// Whether the peeked page came to rest without an icon.
    var lacksIcon = false
    /// Whether the Peek is on its way out, or gone and its icon still leaving.
    private(set) var isClosing = false
    /// When the icon last set off, from `origin` at `velocity`.
    private(set) var startedAt: Date
    private var origin = 0.0
    private var velocity = 0.0

    // MARK: - Initializers

    init(requestID: UUID, startedAt: Date) {
        self.requestID = requestID
        self.startedAt = startedAt
    }

    // MARK: - Actions - Reading

    /// When the icon comes to rest.
    func settlesAt(_ pace: BrowserPeekPace) -> Date {
        BrowserTransientMotion.settledAt(startedAt, pace: pace)
    }

    /// How far the icon has come at `date`: zero behind the tab's own icon,
    /// one at rest in front of it, and a little past either as it springs.
    func progress(at date: Date, pace: BrowserPeekPace) -> Double {
        travel(at: date, pace: pace).progress
    }

    private func travel(at date: Date, pace: BrowserPeekPace) -> (progress: Double, velocity: Double) {
        BrowserTransientMotion.travel(
            from: origin, velocity: velocity, to: isClosing ? 0 : 1, since: startedAt, at: date, pace: pace)
    }

    // MARK: - Mutators

    /// Turns the icon back at `date`, from where it stands.
    mutating func close(at date: Date, pace: BrowserPeekPace) {
        guard !isClosing else { return }
        let reached = travel(at: date, pace: pace)
        origin = reached.progress
        velocity = reached.velocity
        startedAt = date
        isClosing = true
    }
}
