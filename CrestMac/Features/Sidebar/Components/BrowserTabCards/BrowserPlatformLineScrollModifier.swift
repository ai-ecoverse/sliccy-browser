import SwiftUI

/// On the Mac a line of cards has no Space pager to keep its drags from.
struct BrowserPlatformLineScrollModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
    }
}
