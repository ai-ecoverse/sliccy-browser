import SwiftUI

/// The window's bar along the top of the page as its own hosting view draws
/// it: over the page's area, which that view fills, frame by frame.
struct BrowserShellStagePageBar<Content: View>: View {
    // MARK: - Variables

    let content: (Anchor<CGRect>?) -> Content
    /// Where the stage has the page and the top bar's pieces from the bars'
    /// leading end.
    let room: BrowserShellStageBarRoom

    // MARK: - Actions - Presentation

    var body: some View {
        Color.clear
            .anchorPreference(key: BrowserRootPageBoundsKey.self, value: .bounds) { $0 }
            .overlayPreferenceValue(BrowserRootPageBoundsKey.self, content)
            .environment(\.browserShellStageBarRoom, room)
    }
}
