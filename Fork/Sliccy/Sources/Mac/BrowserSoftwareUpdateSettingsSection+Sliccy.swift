#if SLICCY && os(macOS)
    import SwiftUI

    /// The App Store and TestFlight update Sliccy Browser, so About has no
    /// updates to set.
    struct BrowserSoftwareUpdateSettingsSection: View {
        var body: some View { EmptyView() }
    }
#endif
