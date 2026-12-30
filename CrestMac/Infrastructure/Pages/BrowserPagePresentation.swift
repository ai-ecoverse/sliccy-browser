/// How a window shows the page in one of its hosts.
enum BrowserPagePresentation {
    /// Off screen, in a Space the window does not show. The Space keeps its
    /// page's view in its host so the page keeps its place, but the page's
    /// engine treats it as hidden, as it does a tab the person switched away
    /// from.
    case hidden
    /// On screen in a Space the person swipes to or from, which draws the
    /// page as it moves. The engine keeps rendering the page, which takes no
    /// input or focus until its Space settles.
    case preview
    /// The page the window presents to the person.
    case presented
}
