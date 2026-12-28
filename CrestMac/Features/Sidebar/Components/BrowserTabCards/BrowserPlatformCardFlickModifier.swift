import SwiftUI

/// On the Mac a card closes by its X, so nothing here answers a flick.
struct BrowserPlatformCardFlickModifier: ViewModifier {
    let isEnabled: Bool
    let direction: BrowserTabCardFlick.Direction
    let mayBegin: (_ hasRested: Bool) -> Bool
    let changed: (BrowserTabCardFlick.Phase) -> Void

    func body(content: Content) -> some View {
        content
    }
}
