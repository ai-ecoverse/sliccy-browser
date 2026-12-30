import UIKit

typealias BrowserPlatformWindow = UIWindow

/// Draws one question as an alert over its window.
@MainActor
final class BrowserPlatformQuestionSheet {
    // MARK: - Types

    typealias Pressed = @MainActor (BrowserQuestion.Button?, BrowserQuestion.Entry) -> Void

    // MARK: - Variables

    private let question: BrowserQuestion
    private let pressed: Pressed
    private let alert: UIAlertController

    // MARK: - Initializers

    /// Draws `question`, whose button `pressed` hears, with what its fields hold.
    init(_ question: BrowserQuestion, pressed: @escaping Pressed) {
        self.question = question
        self.pressed = pressed
        alert = UIAlertController(
            title: question.title, message: question.paragraphs.joined(separator: "\n\n"), preferredStyle: .alert)
        addFields()
        for button in question.buttons { add(button) }
    }

    // MARK: - Actions - Windows

    /// The window `place` shows in, or else the one the person is using.
    static func window(for place: (any BrowserQuestionPlace)?) -> UIWindow? {
        place?.questionWindow ?? MobileBrowserDialogPresenter.windowInUse
    }

    // MARK: - Actions - Showing

    /// Shows the question over `window`, or declines it when nothing can.
    func show(in window: UIWindow?) {
        guard let presenter = MobileBrowserDialogPresenter.topViewController(in: window) else {
            pressed(question.declining, BrowserQuestion.Entry())
            return
        }
        presenter.present(alert, animated: true)
    }

    /// Closes the question unanswered, then calls `closed`.
    func close(then closed: @escaping @MainActor () -> Void) {
        guard let presenter = alert.presentingViewController else { return closed() }
        presenter.dismiss(animated: true, completion: closed)
    }

    // MARK: - Actions - Buttons

    /// Adds `button`. The one that keeps things as they are is the cancel, and
    /// Return presses it too where the question says so; one that goes on with
    /// what the question warns about is red.
    private func add(_ button: BrowserQuestion.Button) {
        if let signIn = question.signIn, button.isDefault { return addSignIn(button, signIn) }
        let cancels = button.answersEscape && question.buttons.count > 1
        let warned = button.isDestructive || question.warns && question.signIn == nil
        add(title: button.title, style: cancels ? .cancel : warned ? .destructive : .default, for: button)
        if cancels, button.isDefault { alert.preferredAction = alert.actions.last }
    }

    /// An alert has no checkbox, so saving the sign-in is a button of its own.
    private func addSignIn(_ button: BrowserQuestion.Button, _ signIn: BrowserQuestion.SignIn) {
        add(title: String(localized: "Sign In Once"), style: .default, for: button)
        guard signIn.savingSpaceName != nil else { return }
        add(title: String(localized: "Sign In & Save"), style: .default, for: button, savesSignIn: true)
    }

    private func add(
        title: String, style: UIAlertAction.Style, for button: BrowserQuestion.Button, savesSignIn: Bool = false
    ) {
        alert.addAction(
            UIAlertAction(title: title, style: style) { [weak self] _ in
                guard let self else { return }
                pressed(button, entry(savesSignIn: savesSignIn))
            })
    }

    // MARK: - Actions - Fields

    private func addFields() {
        if let start = question.text {
            alert.addTextField { $0.text = start }
        } else if let signIn = question.signIn {
            alert.addTextField { field in
                field.placeholder = String(localized: PromptLabel.username.text)
                field.text = signIn.suggestedUsername
                field.textContentType = .username
                field.autocapitalizationType = .none
                field.autocorrectionType = .no
            }
            alert.addTextField { field in
                field.placeholder = String(localized: PromptLabel.password.text)
                field.isSecureTextEntry = true
                field.textContentType = .password
            }
        }
    }

    private func entry(savesSignIn: Bool) -> BrowserQuestion.Entry {
        let fields = (alert.textFields ?? []).map { $0.text ?? "" }
        guard question.signIn != nil else { return BrowserQuestion.Entry(text: fields.first ?? "") }
        return BrowserQuestion.Entry(
            username: fields.first ?? "", password: fields.last ?? "", savesSignIn: savesSignIn)
    }
}
