import AppKit

/// How the person is clicking a control that opens a page as a link does,
/// read from AppKit's events for the core's link rules, as
/// `WKNavigationAction.linkGesture` reads a page's own links.
extension LinkGesture {
    // MARK: - Static Variables

    private static let clickEventTypes: Set<NSEvent.EventType> = [
        .leftMouseDown, .leftMouseUp, .otherMouseDown, .otherMouseUp,
    ]

    private static let plainClick = LinkGesture(
        userActivated: true, topLevel: true, modifiers: [], middleClick: false)

    /// The click the control is answering: the keys it was made with and
    /// whether it was the middle button. A key equivalent such as ⌘O is no
    /// click, so it opens the page as a plain click does.
    @MainActor static var currentClick: LinkGesture {
        guard let event = NSApp.currentEvent, clickEventTypes.contains(event.type) else { return plainClick }
        return LinkGesture(
            userActivated: true, topLevel: true, modifiers: ShortcutModifiers(event.modifierFlags),
            middleClick: event.buttonNumber == 2)
    }

    /// A plain click made with the keys held now, for showing what a click
    /// would do before it is made.
    static var clickWithHeldKeys: LinkGesture {
        LinkGesture(
            userActivated: true, topLevel: true, modifiers: ShortcutModifiers(NSEvent.modifierFlags),
            middleClick: false)
    }
}
