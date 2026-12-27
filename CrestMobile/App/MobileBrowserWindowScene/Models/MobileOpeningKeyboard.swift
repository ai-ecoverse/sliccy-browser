import Observation

/// Whether a window's command palettes take the keyboard as they show, which
/// a Start Page's does, while Crest opens.
///
/// Crest opening, from a launch or back from the background, leaves the
/// keyboard down, unless the person has Crest start on a new tab, whose launch
/// brings it up for that tab as a new tab does. A link another app hands Crest
/// never brings it up, whatever that setting says: not over its Peek, not on
/// the Start Page under it, and not once the Peek closes. Until then a
/// palette's field takes the keyboard only when the person reaches for it,
/// not when the window restores its focus. The keyboard comes up again as
/// soon as the person chooses what the window shows, with a new tab, the
/// address field or a tab of their own, and once the window shows a page,
/// Crest has opened. A Space the person goes to that shows its Start Page
/// leaves the keyboard down the same way.
@Observable
@MainActor
final class MobileOpeningKeyboard {
    // MARK: - Variables

    /// Whether a palette showing now leaves the keyboard down. A launch holds
    /// it from the start.
    private(set) var holdsKeyboard = true
    /// Whether a link from another app holds the keyboard, which the new tab
    /// a launch starts on leaves held.
    @ObservationIgnored private var holdsForLink = false
    /// Whether the window shows a page rather than a Start Page.
    @ObservationIgnored private var showsPage = false
    /// The window whose keyboard this is.
    @ObservationIgnored private let anchor: MobileWindowAnchor

    // MARK: - Initializers

    init(anchor: MobileWindowAnchor) {
        self.anchor = anchor
    }

    // MARK: - Actions - Opening

    /// The scene went to the background. Coming back opens Crest again, so
    /// a Start Page puts its keyboard away, unless Crest starts on a new tab.
    func sceneEntersBackground(startsOnNewTab: Bool) {
        guard !startsOnNewTab, !showsPage else { return }
        holdsKeyboard = true
        anchor.putKeyboardAway()
    }

    /// Another app handed Crest a link: whatever has the keyboard gives it
    /// up, and the Start Page keeps it down until the person asks for it.
    func linkArrives() {
        anchor.putKeyboardAway()
        guard !showsPage else { return }
        holdsKeyboard = true
        holdsForLink = true
    }

    /// The link from another app has its Peek or tab. What took the keyboard
    /// as it arrived gives it up again.
    func linkOpened() {
        anchor.putKeyboardAway()
    }

    /// The launch starts on a new tab, which takes the keyboard, unless a
    /// link from another app opened Crest.
    func launchOpensNewTab() {
        guard !holdsForLink else { return }
        release()
    }

    /// The person went to a Space that shows its Start Page, which keeps the
    /// keyboard down until they reach for the field.
    func spaceOpensOnStartPage() {
        anchor.putKeyboardAway()
        holdsKeyboard = true
    }

    // MARK: - Actions - Person

    /// The person chose what the window shows: a new tab, the address field
    /// or a tab of their own. Crest has opened.
    func personTakesOver() {
        release()
    }

    /// Follows whether the window shows a page. Once it does, Crest has
    /// opened, and a Start Page the person comes to later takes the keyboard
    /// as it always does.
    func windowShows(page: Bool) {
        showsPage = page
        if page { release() }
    }

    // MARK: - Actions - Keyboard

    private func release() {
        holdsForLink = false
        if holdsKeyboard { holdsKeyboard = false }
    }
}
