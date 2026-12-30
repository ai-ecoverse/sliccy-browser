import SwiftUI

/// Keeps what an editor, the command palette, a Peek or a Quick Window lies
/// over out of VoiceOver's reach. WebKit's content answers VoiceOver itself, so
/// SwiftUI's own hiding does not reach the pages inside, and they are told as
/// well.
struct MobileCoveredContent: ViewModifier {
    let isCovered: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(isCovered)
            .transformEnvironment(\.mobilePageIsCovered) { $0 = $0 || isCovered }
    }
}

extension EnvironmentValues {
    /// Whether something lies over the page, which VoiceOver then passes by.
    @Entry var mobilePageIsCovered = false
}
