import SwiftUI

/// Marks a saved tab that has left its saved address, and returns it there.
struct BrowserTabSavedLocationIndicator: View {
    /// Whether the window shows the tab, which Return to Saved's keys act on.
    var isShown = false
    let restore: () -> Void

    var body: some View {
        Text(verbatim: "/")
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(.tertiary)
            .frame(width: 14, height: CrestLayout.minimumHitTarget)
            .contentShape(.rect)
            #if os(iOS) || os(visionOS)
                .onTapGesture(count: 2, perform: restore)
            #endif
            .commandHelp(
                isShown ? .returnToSavedAddress : nil, titled: String(localized: "Away from saved location"),
                reason: String(localized: "Double-click to return to the saved URL")
            )
            .accessibilityElement()
            .accessibilityLabel("Away from saved location")
            .accessibilityHint("Double-click to return to the saved URL")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text("Return to Saved URL"), restore)
    }

}

#if DEBUG
    #Preview("Component") {
        BrowserTabSavedLocationIndicator(restore: {}).padding()
    }
#endif
