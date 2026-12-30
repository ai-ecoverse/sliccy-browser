import SwiftUI

/// The field a saved address is typed in. The popover gives it the keyboard
/// as it opens.
struct BrowserPlatformSavedAddressField: View {
    // MARK: - Variables

    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void

    @FocusState private var isFocused: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        TextField("URL", text: $text)
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .focused($isFocused)
            .crestFieldSurface(isFocused: isFocused)
            .accessibilityIdentifier("saved-address-field")
            .onSubmit {
                submit()
                // A refused address stays, with the field still ready for it.
                Task { @MainActor in isFocused = true }
            }
            .onKeyPress(.escape) {
                cancel()
                return .handled
            }
    }
}
