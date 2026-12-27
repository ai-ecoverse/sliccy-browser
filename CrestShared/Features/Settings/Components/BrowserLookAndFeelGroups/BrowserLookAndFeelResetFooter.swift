import SwiftUI

/// The one place every Look and Feel choice on this device goes back at once.
struct BrowserLookAndFeelResetFooter: View {
    /// Puts back every appearance choice the core keeps.
    let resetAppearance: () -> Void
    /// Puts back the app icon, which the platform keeps.
    let resetAppIcon: () -> Void

    @State private var confirmsReset = false

    var body: some View {
        Section {
            HStack {
                Spacer()
                Button("Reset All…") { confirmsReset = true }
                    .accessibilityIdentifier("reset-look-and-feel")
            }
            .crestFormRowButtons()
            .confirmationDialog(
                "Reset all Look and Feel settings?",
                isPresented: $confirmsReset,
                titleVisibility: .visible
            ) {
                Button("Reset All", role: .destructive, action: reset)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Window, tab, address field, folder, and app icon choices return to their defaults.")
            }
        } footer: {
            CrestFormFootnote("Applies to every Space on this device. Doesn’t sync.")
        }
    }

    private func reset() {
        resetAppearance()
        resetAppIcon()
    }
}
