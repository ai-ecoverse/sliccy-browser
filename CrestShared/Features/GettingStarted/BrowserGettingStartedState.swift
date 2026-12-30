import Foundation
import Observation

@Observable @MainActor
final class BrowserGettingStartedState {
    let practice = BrowserGettingStartedPractice()
    let scroll = BrowserNativeScrollState()
    var chapter = GuideChapter.tabs
    var lesson = GuideLesson.pin
}
