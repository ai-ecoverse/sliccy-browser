import SwiftUI

/// A Mac's layout is arranged in the window itself, so its settings offer
/// nothing for it here.
struct BrowserPlatformLayoutSettingsSection: View {
    let core: CrestCore

    var body: some View {
        EmptyView()
    }
}
