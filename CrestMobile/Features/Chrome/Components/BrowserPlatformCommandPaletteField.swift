import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

extension EventModifiers {
    /// The modifier keys UIKit reports, as SwiftUI names them.
    init(_ flags: UIKeyModifierFlags) {
        var modifiers: EventModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.alternate) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        self = modifiers
    }
}

extension UIKeyModifierFlags {
    /// The modifier keys SwiftUI names, as UIKit reports them.
    init(_ modifiers: EventModifiers) {
        var flags: UIKeyModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.option) { flags.insert(.alternate) }
        if modifiers.contains(.control) { flags.insert(.control) }
        self = flags
    }
}

struct BrowserPlatformCommandPaletteField: UIViewRepresentable {
    let model: BrowserCommandPaletteModel
    let presentation: BrowserCommandPalettePresentation
    let identifier: String
    let focused: Bool

    /// Whether the window's palettes leave the keyboard down while Crest
    /// opens, which the person reaching for this field ends.
    @Environment(MobileOpeningKeyboard.self) private var openingKeyboard: MobileOpeningKeyboard?

    func makeUIView(context: Context) -> CompletionField {
        makeField(coordinator: context.coordinator)
    }

    func makeField(coordinator: Coordinator) -> CompletionField {
        let field = CompletionField()
        field.text = model.query
        field.font = .preferredFont(forTextStyle: presentation.input.platformTextStyle)
        field.adjustsFontForContentSizeCategory = true
        field.placeholder = model.fieldPlaceholder
        // A URL keyboard would remove the space bar multi-word searches need.
        field.keyboardType = .default
        field.textContentType = nil
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.returnKeyType = .go
        field.accessibilityLabel = String(localized: "Command Palette")
        field.accessibilityIdentifier = identifier
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = coordinator
        field.model = model
        field.reached = { [weak coordinator] in coordinator?.openingKeyboard?.personTakesOver() }
        field.addTarget(coordinator, action: #selector(Coordinator.editingChanged), for: .editingChanged)
        coordinator.field = field
        model.applyCompletion = { [weak coordinator = coordinator] text, range in
            coordinator?.insert(text, replacementRange: range)
        }
        model.replaceText = { [weak coordinator] text in
            coordinator?.replaceText(text)
        }
        return field
    }

    func updateUIView(_ field: CompletionField, context: Context) {
        context.coordinator.openingKeyboard = openingKeyboard
        if !field.isFirstResponder, field.text != model.query { field.text = model.query }
        field.refreshSuffix()
        if focused, !context.coordinator.didRequestFocus {
            context.coordinator.didRequestFocus = true
            DispatchQueue.main.async { [weak field, model] in
                guard let field else { return }
                // SwiftUI may have given the field the keyboard already, and
                // what was typed since is the person's: only what the palette
                // opened with is selected, so the first key replaces it.
                if !field.isFirstResponder { field.becomeFirstResponder() }
                if !model.openedWith.isEmpty, field.text == model.openedWith { field.selectAll(nil) }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        let model: BrowserCommandPaletteModel
        weak var field: CompletionField?
        weak var openingKeyboard: MobileOpeningKeyboard?
        var didRequestFocus = false
        private var isReplacingText = false
        /// Whether Return arrived while the field's text was being replaced.
        private var returnsAfterReplacing = false
        /// The text the palette last heard the field holds.
        private var reportedText: String

        init(model: BrowserCommandPaletteModel) {
            self.model = model
            reportedText = model.query
        }

        @objc func editingChanged() {
            guard !isReplacingText, let field, let range = field.selectedTextRange else { return }
            reportedText = field.text ?? ""
            model.updateCompletionEditing(
                text: reportedText,
                selection: NSRange(
                    location: field.offset(from: field.beginningOfDocument, to: range.start),
                    length: field.offset(from: range.start, to: range.end)),
                isComposing: field.markedTextRange != nil
            )
            field.refreshSuffix()
        }

        func textFieldDidChangeSelection(_ textField: UITextField) { editingChanged() }

        /// While Crest opens, only the person reaching for the field gives it
        /// the keyboard, not the focus the window restores as it comes back.
        func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
            !(openingKeyboard?.holdsKeyboard ?? false)
        }

        /// What the person typed while the field was on its way comes first,
        /// replacing only what the palette opened with, then their Return.
        func textFieldDidBeginEditing(_ textField: UITextField) {
            guard let typed = BrowserCommandPaletteTypeahead.handOver(in: textField.window) else {
                editingChanged()
                return
            }
            if !model.openedWith.isEmpty, textField.text == model.openedWith { textField.selectAll(nil) }
            if !typed.text.isEmpty { textField.insertText(typed.text) }
            editingChanged()
            if typed.returns { model.pressReturn() }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            model.rejectURLCompletion()
            field?.refreshSuffix()
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            guard textField.markedTextRange == nil else { return false }
            guard !isReplacingText else {
                returnsAfterReplacing = true
                return false
            }
            model.pressReturn()
            return false
        }

        /// The screen keyboard's Tab types a tab, which runs the palette's Tab
        /// chain as a hardware keyboard's Tab does.
        func textField(
            _ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String
        )
            -> Bool
        {
            guard string == "\t", textField.markedTextRange == nil else { return true }
            model.pressTab()
            field?.refreshSuffix()
            return false
        }

        /// Replaces the text the palette knows of, and leaves the cursor at the
        /// end. Typing over the old text lets Undo bring that back.
        ///
        /// Selecting the old text first delivers the keys a hardware keyboard
        /// has waiting for the field, so what they changed at its end is
        /// carried over to the new text, and a Return among them runs once the
        /// palette is done.
        func replaceText(_ text: String) {
            guard let field else { return }
            isReplacingText = true
            defer {
                isReplacingText = false
                editingChanged()
                if returnsAfterReplacing {
                    returnsAfterReplacing = false
                    Task { [model] in model.pressReturn() }
                }
            }
            guard field.isFirstResponder else {
                field.text = text
                return
            }
            selectAll(in: field)
            let held = field.text ?? ""
            let kept = held.commonPrefix(with: reportedText, options: .literal)
            let deleted = reportedText.count - kept.count
            // The keys that arrived moved the end of what is selected.
            if held != reportedText { selectAll(in: field) }
            field.insertText(String(text.dropLast(deleted)) + held.dropFirst(kept.count))
        }

        private func selectAll(in field: CompletionField) {
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
        }

        func insert(_ text: String, replacementRange: NSRange) {
            guard let field, field.markedTextRange == nil, field.text?.utf16.elementsEqual(model.query.utf16) == true,
                let range = field.selectedTextRange, range.isEmpty,
                field.compare(range.end, to: field.endOfDocument) == .orderedSame
            else { return }
            guard let start = field.position(from: field.beginningOfDocument, offset: replacementRange.location),
                let end = field.position(from: start, offset: replacementRange.length),
                let replacement = field.textRange(from: start, to: end)
            else { return }
            field.selectedTextRange = replacement
            field.insertText(text)
            editingChanged()
        }
    }

    final class CompletionField: UITextField {
        weak var model: BrowserCommandPaletteModel?
        /// The person reached for the field, with a touch or VoiceOver,
        /// before it asks to take the keyboard.
        var reached: (() -> Void)?
        private let suffixLabel = UIHostingConfiguration {
            BrowserURLCompletionSuffix(text: "", font: .title2, isVisible: false)
        }.margins(.all, 0).makeContentView()
        private var renderedSuffix = ""
        private var renderedFont: UIFont?
        /// The presses the window held for a new palette as they began,
        /// whose other phases never reach the text system either.
        private var heldPresses: Set<UIPress> = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            suffixLabel.isAccessibilityElement = false
            suffixLabel.isUserInteractionEnabled = false
            suffixLabel.isHidden = true
            addSubview(suffixLabel)
            clipsToBounds = true
            addGestureRecognizer(Reach { [weak self] in self?.reached?() })
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func accessibilityActivate() -> Bool {
            reached?()
            return super.accessibilityActivate()
        }

        /// Delete in an empty field leaves the site search or scope. The text
        /// system asks the delegate nothing when there is no text to delete.
        override func deleteBackward() {
            if !hasText, markedTextRange == nil, model?.leaveScope() == true {
                refreshSuffix()
                return
            }
            super.deleteBackward()
        }

        /// A hardware keyboard's Tab runs the palette's Tab chain, Shift-Tab
        /// moves back, Right Arrow accepts the completion, and Return with
        /// Command, Shift or Option opens the row where those keys choose.
        override var keyCommands: [UIKeyCommand]? {
            guard markedTextRange == nil else { return super.keyCommands }
            var commands = [
                command("\t", [], #selector(pressTab), String(localized: "Complete or Search Site")),
                command("\t", .shift, #selector(pressBacktab), nil),
                command(UIKeyCommand.inputEscape, [], #selector(pressEscape), nil),
            ]
            if model?.urlCompletion != nil || model?.selectedEditableAddress != nil {
                commands.append(command(UIKeyCommand.inputRightArrow, [], #selector(pressRightArrow), nil))
            }
            for mask in model?.openingModifiers ?? [] {
                commands.append(
                    command(
                        "\r", UIKeyModifierFlags(EventModifiers(paletteModifiers: mask)), #selector(pressReturn(_:)),
                        nil))
            }
            return (super.keyCommands ?? []) + commands
        }

        private func command(_ input: String, _ modifiers: UIKeyModifierFlags, _ action: Selector, _ title: String?)
            -> UIKeyCommand
        {
            let command = UIKeyCommand(input: input, modifierFlags: modifiers, action: action)
            if let title { command.discoverabilityTitle = title }
            command.wantsPriorityOverSystemBehavior = true
            return command
        }

        @objc private func pressRightArrow() {
            guard let model else { return }
            _ = model.acceptURLCompletion() || model.fillSelectedRowAddress()
            refreshSuffix()
        }

        @objc private func pressTab() {
            model?.pressTab()
            refreshSuffix()
        }

        @objc private func pressBacktab() {
            model?.pressBacktab()
        }

        @objc private func pressEscape() {
            guard let model else { return }
            if model.leaveScope() { return }
            if model.urlCompletion != nil {
                model.rejectURLCompletion()
                refreshSuffix()
            } else {
                model.dismiss()
            }
        }

        @objc private func pressReturn(_ command: UIKeyCommand) {
            model?.updateHeldModifiers(EventModifiers(command.modifierFlags))
            model?.pressReturn(modifiers: EventModifiers(command.modifierFlags))
        }

        /// A held modifier key shows where Return opens the selected row.
        /// Keys pressed as a new palette replaces this one belong to the new
        /// palette, which the window holds them for.
        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let held = BrowserCommandPaletteTypeahead.take(presses, in: window)
            heldPresses.formUnion(held)
            let presses = presses.subtracting(held)
            model?.updateHeldModifiers(EventModifiers(event?.modifierFlags ?? []))
            if !presses.isEmpty { super.pressesBegan(presses, with: event) }
        }

        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let presses = presses.subtracting(heldPresses)
            if !presses.isEmpty { super.pressesChanged(presses, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let held = presses.intersection(heldPresses)
            heldPresses.subtract(held)
            let presses = presses.subtracting(held)
            model?.updateHeldModifiers(
                EventModifiers(event?.modifierFlags ?? []).subtracting(
                    EventModifiers(presses.compactMap(\.key?.modifierFlags).reduce([]) { $0.union($1) })))
            if !presses.isEmpty { super.pressesEnded(presses, with: event) }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let held = presses.intersection(heldPresses)
            heldPresses.subtract(held)
            let presses = presses.subtracting(held)
            if !presses.isEmpty { super.pressesCancelled(presses, with: event) }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            refreshSuffix()
        }

        func refreshSuffix() {
            if let model, placeholder != model.fieldPlaceholder { placeholder = model.fieldPlaceholder }
            guard isFirstResponder, markedTextRange == nil,
                let proposal = model?.urlCompletion, let range = selectedTextRange
            else {
                if !suffixLabel.isHidden {
                    suffixLabel.isHidden = true
                    suffixLabel.configuration = UIHostingConfiguration {
                        BrowserURLCompletionSuffix(text: "", font: .title2, isVisible: false)
                    }.margins(.all, 0)
                }
                accessibilityHint = nil
                return
            }
            let caret = caretRect(for: range.end)
            if suffixLabel.isHidden || renderedSuffix != proposal.suffix || renderedFont != font {
                renderedSuffix = proposal.suffix
                renderedFont = font
                let suffixFont = Font(font ?? .preferredFont(forTextStyle: .title2))
                suffixLabel.configuration = UIHostingConfiguration {
                    BrowserURLCompletionSuffix(text: proposal.suffix, font: suffixFont)
                }.margins(.all, 0)
            }
            suffixLabel.frame = CGRect(
                x: caret.maxX, y: caret.minY, width: max(0, bounds.maxX - caret.maxX), height: caret.height)
            suffixLabel.isHidden = false
            accessibilityHint = model?.completionHelp
        }
    }

    /// Notes a touch landing on the field as it begins, then steps aside, so
    /// the field's own gestures run as always.
    final class Reach: UIGestureRecognizer {
        private let touched: () -> Void

        init(touched: @escaping () -> Void) {
            self.touched = touched
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            touched()
            state = .failed
        }
    }
}
