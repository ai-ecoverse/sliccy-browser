import AppKit

typealias BrowserPlatformWindow = NSWindow

/// Draws one question as an alert: a sheet on its window, or on its own while
/// Crest has none.
@MainActor
final class BrowserPlatformQuestionSheet {
    // MARK: - Types

    typealias Pressed = @MainActor (BrowserQuestion.Button?, BrowserQuestion.Entry) -> Void

    // MARK: - Static Variables

    private static let fieldWidth: CGFloat = 300

    // MARK: - Variables

    private let question: BrowserQuestion
    private let pressed: Pressed
    private let alert = NSAlert()
    private var text: NSTextField?
    private var username: NSTextField?
    private var password: NSSecureTextField?
    private var savesSignIn: NSButton?
    /// The question closed unanswered, so the alert's own answer is ignored.
    private var isClosed = false

    // MARK: - Initializers

    /// Draws `question`, whose button `pressed` hears, with what its fields hold.
    init(_ question: BrowserQuestion, pressed: @escaping Pressed) {
        self.question = question
        self.pressed = pressed
        alert.messageText = question.title
        alert.informativeText = question.paragraphs.joined(separator: "\n\n")
        alert.alertStyle = question.warns ? .warning : .informational
        addFields()
        for button in question.buttons { add(button) }
    }

    // MARK: - Actions - Windows

    /// The window `place` shows in, or else, as when it is hidden or
    /// minimized, the key or main window, or Crest's frontmost one while Crest
    /// is in the background. A sheet on that window stands for it.
    static func window(for place: (any BrowserQuestionPlace)?) -> NSWindow? {
        var window =
            place?.questionWindow ?? NSApp.keyWindow ?? NSApp.mainWindow
            ?? NSApp.orderedWindows.first { $0.isVisible && $0.canBecomeKey && $0.sheetParent == nil }
        while let parent = window?.sheetParent { window = parent }
        return window
    }

    // MARK: - Actions - Showing

    /// Shows the question on `window`. One that comes forward activates Crest
    /// first, so a quit asked from outside it, such as a logout, never waits on
    /// a question the person can't see.
    func show(in window: NSWindow?) {
        if question.comesForward, !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        guard let window else { return answer(alert.runModal()) }
        alert.beginSheetModal(for: window) { [self] in answer($0) }
    }

    /// Closes the question unanswered, then calls `closed`.
    func close(then closed: @escaping @MainActor () -> Void) {
        isClosed = true
        if let parent = alert.window.sheetParent {
            parent.endSheet(alert.window, returnCode: .cancel)
        } else if alert.window.isVisible {
            NSApp.stopModal(withCode: .cancel)
        }
        closed()
    }

    private func answer(_ response: NSApplication.ModalResponse) {
        guard !isClosed else { return }
        let index = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        let button = question.buttons.indices.contains(index) ? question.buttons[index] : question.declining
        pressed(
            button,
            BrowserQuestion.Entry(
                text: text?.stringValue ?? "", username: username?.stringValue ?? "",
                password: password?.stringValue ?? "", savesSignIn: savesSignIn?.state == .on))
    }

    // MARK: - Actions - Buttons

    /// Adds `button` with the keys the question says press it. A button answers
    /// one key, so one nobody sees answers Escape for a button Return presses.
    private func add(_ button: BrowserQuestion.Button) {
        let native = alert.addButton(withTitle: button.title)
        native.hasDestructiveAction = button.isDestructive
        native.keyEquivalent = button.isDefault ? "\r" : button.answersEscape ? "\u{1b}" : ""
        guard button.isDefault, button.answersEscape else { return }
        if question.buttons.count > 1 { alert.window.initialFirstResponder = native }
        let escape = NSButton(title: "", target: native, action: #selector(NSButton.performClick(_:)))
        escape.keyEquivalent = "\u{1b}"
        escape.isBordered = false
        escape.refusesFirstResponder = true
        // Its cell is what VoiceOver would name.
        escape.setAccessibilityElement(false)
        escape.cell?.setAccessibilityElement(false)
        escape.frame = .zero
        alert.window.contentView?.addSubview(escape)
    }

    // MARK: - Actions - Fields

    private func addFields() {
        if let start = question.text {
            let field = NSTextField(string: start)
            field.frame = NSRect(x: 0, y: 0, width: Self.fieldWidth, height: 24)
            alert.accessoryView = field
            text = field
        } else if let signIn = question.signIn {
            add(signIn)
        }
    }

    private func add(_ signIn: BrowserQuestion.SignIn) {
        let username = NSTextField(string: signIn.suggestedUsername)
        username.placeholderString = String(localized: PromptLabel.username.text)
        let password = NSSecureTextField(string: "")
        password.placeholderString = String(localized: PromptLabel.password.text)
        for field in [username, password] { field.setAccessibilityLabel(field.placeholderString) }
        let height: CGFloat = signIn.savingSpaceName == nil ? 56 : 84
        let fields = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: height))
        username.frame = NSRect(x: 0, y: height - 24, width: 280, height: 24)
        password.frame = NSRect(x: 0, y: height - 56, width: 280, height: 24)
        fields.addSubview(username)
        fields.addSubview(password)
        if let spaceName = signIn.savingSpaceName {
            let saves = NSButton(
                checkboxWithTitle: String(localized: "Save in \(spaceName)"), target: nil, action: nil)
            saves.state = .on
            saves.setAccessibilityLabel(String(localized: "Save this sign-in in the Space “\(spaceName)”"))
            saves.frame = NSRect(x: 0, y: 0, width: 280, height: 20)
            fields.addSubview(saves)
            savesSignIn = saves
        }
        alert.accessoryView = fields
        alert.window.initialFirstResponder = username
        (self.username, self.password) = (username, password)
    }
}
