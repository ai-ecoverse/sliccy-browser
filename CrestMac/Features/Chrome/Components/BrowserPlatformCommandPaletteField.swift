import AppKit
import SwiftUI

extension EventModifiers {
    /// The modifier keys AppKit reports, as SwiftUI names them.
    init(_ flags: NSEvent.ModifierFlags) {
        var modifiers: EventModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        self = modifiers
    }
}

/// A native single-line editor. The suffix is a noninteractive overlay on
/// its field editor, never an attributed replacement for the entered text.
struct BrowserPlatformCommandPaletteField: NSViewRepresentable {
    let model: BrowserCommandPaletteModel
    let presentation: BrowserCommandPalettePresentation
    let identifier: String
    let focused: Bool
    @Environment(\.browserAddressEdit) private var edit

    func makeNSView(context: Context) -> Field {
        let coordinator = context.coordinator
        let field = Field(string: model.query)
        field.isBordered = false
        field.drawsBackground = false
        field.font = .preferredFont(forTextStyle: presentation.input.platformTextStyle)
        field.placeholderString = String(localized: "Search or Enter URL…")
        field.lineBreakMode = .byClipping
        field.maximumNumberOfLines = 1
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.focusRingType = .none
        field.delegate = coordinator
        field.setAccessibilityLabel(
            edit == nil ? String(localized: "Command Palette") : String(localized: "Address and search"))
        field.setAccessibilityIdentifier(identifier)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // The palette opens in place of an address field under the window's
        // title bar, in the top address bar or a Split View card's bar. A
        // click there places the caret and a drag selects, while the bar
        // around the field still moves the window.
        let titleBarArea = BrowserWindowTitleBarControlAreaView(frame: field.bounds)
        titleBarArea.autoresizingMask = [.width, .height]
        field.addSubview(titleBarArea)
        coordinator.field = field
        coordinator.edit = edit
        model.applyCompletion = { [weak coordinator = coordinator] text, range in
            coordinator?.insert(text, replacementRange: range)
        }
        model.replaceText = { [weak coordinator = coordinator] text in
            coordinator?.replaceText(text)
        }
        model.selectsAddress = { [weak coordinator = coordinator] in
            coordinator?.selectsAddress == true
        }
        model.selectAddress = { [weak coordinator = coordinator] in
            coordinator?.selectAddress()
        }
        model.selectForEditing = { [weak coordinator = coordinator] in
            coordinator?.selectForEditing()
        }
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        let canFocus = context.environment.isEnabled && context.environment.spaceContentIsInteractive
        field.isEditable = canFocus
        field.isSelectable = canFocus
        if !canFocus, let editor = field.currentEditor(), field.window?.firstResponder === editor {
            field.window?.makeFirstResponder(nil)
        }
        if field.currentEditor() == nil, field.stringValue != model.query {
            field.stringValue = model.query
        }
        context.coordinator.refreshSuffix()
        field.wantsKeyboard = canFocus && (context.environment.commandPaletteFocusesOnShow || focused)
    }

    static func dismantleNSView(_ field: Field, coordinator: Coordinator) {
        if let window = field.window as? BrowserMacWindow, window.topAddressEditor === field {
            window.topAddressEditor = nil
        }
        field.wantsKeyboard = false
        coordinator.dismantle(field)
    }

    func makeCoordinator() -> Coordinator { Coordinator(model: model, presentation: presentation) }

    /// An eligible field takes the keyboard when it joins its window, even
    /// when SwiftUI hasn't moved focus yet, as with Full Keyboard Access.
    final class Field: NSTextField {
        var wantsKeyboard = false {
            didSet {
                if wantsKeyboard != oldValue { takeKeyboardIfNeeded() }
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            takeKeyboardIfNeeded()
        }

        /// Whether a field that may have the keyboard is being typed in.
        static func holdsKeyboard(in window: NSWindow?) -> Bool {
            let editor = window?.firstResponder as? NSTextView
            return (editor?.delegate as? Field)?.wantsKeyboard == true
        }

        private func takeKeyboardIfNeeded() {
            guard wantsKeyboard, let window else { return }
            if currentEditor() == nil || window.firstResponder !== currentEditor() {
                guard window.makeFirstResponder(self) else { return }
                currentEditor()?.selectAll(nil)
            }
            guard let editor = currentEditor(), window.firstResponder === editor else { return }
            if (delegate as? Coordinator)?.edit != nil {
                (window as? BrowserMacWindow)?.topAddressEditor = self
            }
            BrowserCommandPaletteTypeahead.handOver(in: window)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        let model: BrowserCommandPaletteModel
        let presentation: BrowserCommandPalettePresentation
        weak var field: NSTextField?
        weak var edit: BrowserAddressEdit?
        private var hidesResults: Bool { edit != nil && !model.requestedResults }
        private var suffixLabelStorage: CompletionLabel?
        var suffixLabel: CompletionLabel {
            if let suffixLabelStorage { return suffixLabelStorage }
            let label = CompletionLabel(
                rootView: BrowserURLCompletionSuffix(text: "", font: .title2, isVisible: false))
            label.sizingOptions = []
            label.setAccessibilityElement(false)
            suffixLabelStorage = label
            return label
        }
        /// Watches the modifier keys and modified Returns while the field edits.
        private var keyMonitor: Any?

        init(model: BrowserCommandPaletteModel, presentation: BrowserCommandPalettePresentation = .overlay) {
            self.model = model
            self.presentation = presentation
            super.init()
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            guard let editor = field?.currentEditor() as? NSTextView else { return }
            editor.isAutomaticTextCompletionEnabled = false
            editor.isAutomaticSpellingCorrectionEnabled = false
            editor.isAutomaticQuoteSubstitutionEnabled = false
            editor.isAutomaticDashSubstitutionEnabled = false
            NotificationCenter.default.removeObserver(self)
            NotificationCenter.default.addObserver(
                self, selector: #selector(selectionChanged), name: NSTextView.didChangeSelectionNotification,
                object: editor)
            watchKeys()
            editingChanged()
        }

        /// While the field edits, a held modifier key shows where Return
        /// opens the selected row, and Return with Command, Shift or Option
        /// opens it there; AppKit sends Command-Return to the menus otherwise.
        private func watchKeys() {
            guard keyMonitor == nil else { return }
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
                guard let self, let editor = field?.currentEditor(), event.window === field?.window,
                    event.window?.firstResponder === editor
                else { return event }
                if let edit, edit.isOpening, BrowserCommandPaletteTypeahead.isEditingKey(event) {
                    edit.finishOpening(model)
                }
                model.updateHeldModifiers(EventModifiers(event.modifierFlags))
                guard event.type == .keyDown,
                    BrowserShortcutHardwareKeyCode(rawValue: event.keyCode).map(Self.returnKeys.contains) == true,
                    !event.modifierFlags.intersection([.command, .shift, .option]).isEmpty,
                    (editor as? NSTextView)?.hasMarkedText() != true
                else { return event }
                model.pressReturn(modifiers: EventModifiers(event.modifierFlags), locationOnly: hidesResults)
                return nil
            }
        }

        /// Return and the keypad's Enter.
        private static let returnKeys: Set<BrowserShortcutHardwareKeyCode> = [.returnKey, .keypadEnter]

        private func stopWatchingKeys() {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
            model.updateHeldModifiers([])
        }

        @objc private func selectionChanged(_ notification: Notification) { editingChanged() }

        func controlTextDidChange(_ notification: Notification) { editingChanged() }

        func controlTextDidEndEditing(_ notification: Notification) {
            model.rejectURLCompletion()
            stopWatchingKeys()
            detachSuffix()
        }

        func dismantle(_ field: NSTextField) {
            stopWatchingKeys()
            detachSuffix()
            if field.delegate === self { field.delegate = nil }
            if self.field === field { self.field = nil }
        }

        private func detachSuffix() {
            NotificationCenter.default.removeObserver(
                self, name: NSTextView.didChangeSelectionNotification, object: nil)
            if let suffixLabelStorage {
                suffixLabelStorage.rootView.isVisible = false
                suffixLabelStorage.removeFromSuperview()
                suffixLabelStorage.nextResponder = nil
            }
            field?.setAccessibilityHelp(nil)
        }

        func editingChanged() {
            guard let editor = field?.currentEditor() as? NSTextView else { return }
            if let edit, edit.isOpening, editor.hasMarkedText() || editor.string != model.query {
                edit.finishOpening(model)
            }
            model.updateCompletionEditing(
                text: editor.string, selection: editor.selectedRange(), isComposing: editor.hasMarkedText(),
                suppressesCompletion: editor.undoManager?.isUndoing == true || editor.undoManager?.isRedoing == true)
            refreshSuffix()
        }

        func refreshSuffix() {
            field?.placeholderString = model.fieldPlaceholder
            if model.urlCompletion == nil, model.providerOffer != nil {
                suffixLabelStorage?.isHidden = true
                suffixLabelStorage?.rootView.isVisible = false
                field?.setAccessibilityHelp(model.completionHelp)
                return
            }
            guard let field, let editor = field.currentEditor() as? NSTextView,
                !editor.hasMarkedText(), let proposal = model.urlCompletion,
                let window = editor.window
            else {
                suffixLabelStorage?.isHidden = true
                suffixLabelStorage?.rootView.isVisible = false
                field?.setAccessibilityHelp(nil)
                return
            }
            let label = suffixLabel
            if label.superview !== editor {
                editor.addSubview(label)
                label.nextResponder = editor
            }
            let screenRect = editor.firstRect(forCharacterRange: editor.selectedRange(), actualRange: nil)
            let rect = editor.convert(window.convertFromScreen(screenRect), from: nil)
            label.rootView = BrowserURLCompletionSuffix(
                text: proposal.suffix, font: Font(field.font ?? .preferredFont(forTextStyle: .title2)))
            label.frame = NSRect(
                x: rect.maxX, y: rect.minY, width: max(0, editor.bounds.maxX - rect.maxX), height: rect.height)
            label.isHidden = false
            field.setAccessibilityHelp(model.completionHelp)
        }

        func insert(_ text: String, replacementRange: NSRange) {
            guard let editor = field?.currentEditor() as? NSTextView, !editor.hasMarkedText(),
                editor.string.utf16.elementsEqual(model.query.utf16),
                editor.selectedRange() == NSRange(location: editor.string.utf16.count, length: 0)
            else { return }
            editor.breakUndoCoalescing()
            editor.insertText(text, replacementRange: replacementRange)
            editor.breakUndoCoalescing()
            editingChanged()
        }

        func replaceText(_ text: String) {
            guard let field else { return }
            if let editor = field.currentEditor() as? NSTextView {
                let fullRange = NSRange(location: 0, length: editor.string.utf16.count)
                editor.breakUndoCoalescing()
                editor.insertText(text, replacementRange: fullRange)
                editor.breakUndoCoalescing()
                editor.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
                editingChanged()
                return
            }
            field.stringValue = text
            field.window?.makeFirstResponder(field)
            if let editor = field.currentEditor() as? NSTextView {
                editor.breakUndoCoalescing()
                editor.string = text
                editor.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
                editingChanged()
            }
        }

        /// AppKit reports editing only from the first change to the text, so a
        /// caret placed before it is read from the editor. A field that
        /// doesn't edit yet selects its whole text once it does.
        var selectsAddress: Bool {
            guard let editor = field?.currentEditor() as? NSTextView else { return true }
            return !editor.hasMarkedText()
                && editor.selectedRange() == NSRange(location: 0, length: editor.string.utf16.count)
        }

        /// Replacing a long address leaves the field scrolled to its end.
        func selectAddress() {
            guard let editor = field?.currentEditor() as? NSTextView else { return }
            editor.selectAll(nil)
            editor.scrollRangeToVisible(NSRange(location: 0, length: 0))
            refreshSuffix()
        }

        /// A field that already edits keeps its session, and text an input
        /// method is still composing stays as it is.
        func selectForEditing() {
            guard let field, field.isEditable, let window = field.window else { return }
            if field.currentEditor() == nil || window.firstResponder !== field.currentEditor() {
                guard window.makeFirstResponder(field) else { return }
            }
            guard (field.currentEditor() as? NSTextView)?.hasMarkedText() == false else { return }
            selectAddress()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            perform(selector, in: textView, modifiers: NSApp.currentEvent?.modifierFlags ?? [])
        }

        /// The first navigation key opens the list without skipping the best match.
        private func navigateResults(_ move: () -> Void) -> Bool {
            if hidesResults {
                model.revealResults()
            } else {
                move()
                refreshSuffix()
            }
            return true
        }

        /// Runs the palette's part of an editing command the field received
        /// with `modifiers` held, or answers false to leave it to AppKit.
        /// Control-A and Control-E send the same commands as Option-Up and
        /// Option-Down, so only the modifiers tell them apart.
        func perform(_ selector: Selector, in textView: NSTextView, modifiers: NSEvent.ModifierFlags) -> Bool {
            guard !textView.hasMarkedText() else { return false }
            let shifted = modifiers.contains(.shift)
            let controlHeld = modifiers.contains(.control)
            switch selector {
            case #selector(NSResponder.insertTab(_:)):
                guard !hidesResults else { return true }
                model.pressTab()
                refreshSuffix()
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                guard !hidesResults else { return true }
                model.pressBacktab()
                refreshSuffix()
                return true
            case #selector(NSResponder.moveRight(_:)):
                guard !hidesResults else { return false }
                let handled = model.acceptURLCompletion() || model.fillSelectedRowAddress()
                if handled { refreshSuffix() }
                return handled
            case #selector(NSResponder.moveToEndOfLine(_:)), #selector(NSResponder.moveToEndOfDocument(_:)):
                return model.acceptURLCompletion()
            case #selector(NSResponder.deleteBackward(_:)), #selector(NSResponder.deleteForward(_:)):
                if !hidesResults, shifted, model.forgetSelectedRow() { return true }
                guard selector == #selector(NSResponder.deleteBackward(_:)), textView.string.isEmpty else {
                    return false
                }
                return model.leaveScope()
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                model.pressReturn(modifiers: EventModifiers(modifiers), locationOnly: hidesResults)
                return true
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.moveUp(_:)):
                return navigateResults {
                    let down = selector == #selector(NSResponder.moveDown(_:))
                    if down == presentation.listsUpward { model.moveSelection(by: -1) } else { model.pressDown() }
                }
            case #selector(NSResponder.moveToEndOfParagraph(_:)), #selector(NSResponder.moveToBeginningOfParagraph(_:)):
                let forward = selector == #selector(NSResponder.moveToEndOfParagraph(_:))
                // Control-A and Control-E are line commands, even with the list hidden.
                if controlHeld { return forward && model.acceptURLCompletion() }
                return navigateResults { model.moveSection(by: forward ? 1 : -1) }
            case #selector(NSResponder.cancelOperation(_:)):
                if let edit {
                    edit.escape(model)
                    if !edit.isClosing {
                        selectAddress()
                    }
                    return true
                }
                if model.leaveScope() {
                    refreshSuffix()
                    return true
                }
                if model.urlCompletion != nil {
                    model.rejectURLCompletion()
                    refreshSuffix()
                    return true
                }
                guard presentation.closesOnExit else { return false }
                model.dismiss()
                return true
            default:
                return false
            }
        }
    }

    final class CompletionLabel: NSHostingView<BrowserURLCompletionSuffix> {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func accessibilityChildren() -> [Any]? { [] }
    }
}
