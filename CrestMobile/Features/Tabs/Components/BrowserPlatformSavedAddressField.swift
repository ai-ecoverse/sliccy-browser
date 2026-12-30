import SwiftUI
import UIKit

/// The field a saved address is typed in, which takes the keyboard as its
/// popover opens. SwiftUI's own focus never reaches a field in a popover a
/// held tab's menu opens, so the field asks UIKit for the keyboard itself.
struct BrowserPlatformSavedAddressField: View {
    // MARK: - Variables

    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void

    @State private var isFocused = false

    // MARK: - Actions - Presentation

    var body: some View {
        SavedAddressTextField(text: $text, isFocused: $isFocused, submit: submit, cancel: cancel)
            .crestFieldSurface(isFocused: isFocused)
    }
}

private struct SavedAddressTextField: UIViewRepresentable {
    // MARK: - Variables

    @Binding var text: String
    @Binding var isFocused: Bool
    let submit: () -> Void
    let cancel: () -> Void

    // MARK: - Actions - Presentation

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.text = text
        field.placeholder = String(localized: "URL")
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.accessibilityLabel = String(localized: "Saved URL")
        field.accessibilityIdentifier = "saved-address-field"
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.required, for: .vertical)
        field.delegate = context.coordinator
        field.cancel = { [weak coordinator = context.coordinator] in coordinator?.parent.cancel() }
        field.addTarget(
            context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
    }

    static func dismantleUIView(_ field: Field, coordinator: Coordinator) {
        field.stopAsking()
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    // MARK: - Types

    /// A field that asks for the keyboard once it joins a window, until the
    /// menu that opened its popover has let go of it.
    final class Field: UITextField {
        private static let attempts = 10
        private static let interval = Duration.milliseconds(100)

        var cancel: (() -> Void)?
        private var asking: Task<Void, Never>?

        override var keyCommands: [UIKeyCommand]? {
            let escape = UIKeyCommand(
                input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(pressEscape))
            escape.wantsPriorityOverSystemBehavior = true
            return (super.keyCommands ?? []) + [escape]
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            stopAsking()
            guard window != nil else { return }
            asking = Task { [weak self] in
                for _ in 0..<Self.attempts {
                    do { try await Task.sleep(for: Self.interval) } catch { return }
                    guard let self else { return }
                    if isFirstResponder || becomeFirstResponder() { return }
                }
            }
        }

        func stopAsking() {
            asking?.cancel()
            asking = nil
        }

        @objc private func pressEscape() { cancel?() }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SavedAddressTextField

        init(parent: SavedAddressTextField) { self.parent = parent }

        @objc func editingChanged(_ field: UITextField) { parent.text = field.text ?? "" }

        func textFieldDidBeginEditing(_ textField: UITextField) { parent.isFocused = true }

        func textFieldDidEndEditing(_ textField: UITextField) { parent.isFocused = false }

        /// The field keeps the keyboard, ready for an address that is refused.
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            guard textField.markedTextRange == nil else { return false }
            parent.submit()
            return false
        }
    }
}
