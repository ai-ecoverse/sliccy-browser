import SwiftUI

struct MobileSpacePrivateBrowsingButton: View {
    let isPrivateBrowsing: Bool
    let accentColor: Color
    let action: () -> Void

    private var title: LocalizedStringResource {
        isPrivateBrowsing ? "Leave Private Browsing" : "Private Browsing"
    }

    var body: some View {
        Button(action: action) {
            MobileSpaceUtilityButtonLabel(
                title: title,
                systemImage: BrowserCommand.newPrivateWindow.symbol
            )
        }
        .foregroundStyle(isPrivateBrowsing ? accentColor : Color.primary)
        .commandHelp(.newPrivateWindow, titled: String(localized: title))
        .accessibilityLabel(Text(title))
        .accessibilityValue(isPrivateBrowsing ? "On" : "Off")
        .accessibilityIdentifier(BrowserMobileAccessibilityID.privateBrowsingToggle)
    }
}

#if DEBUG
    #Preview("Toggle private appearance") {
        @Previewable @State var isPrivate = false
        MobileSpacePrivateBrowsingButton(
            isPrivateBrowsing: isPrivate, accentColor: .indigo, action: { isPrivate.toggle() }
        ).padding()
    }
#endif
