import Foundation

/// Where a question belongs, such as the page that asked it. The window is
/// read as the question shows, since a page can move to another meanwhile.
@MainActor
protocol BrowserQuestionPlace: AnyObject {
    /// The window the person sees this in now, or nil while none shows it.
    var questionWindow: BrowserPlatformWindow? { get }
}
