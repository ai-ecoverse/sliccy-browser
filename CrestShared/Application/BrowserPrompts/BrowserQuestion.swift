import Foundation

/// A question as a window draws it, whatever asks it: its words, its fields
/// and its buttons in order, each saying which keys press it and what it does.
@MainActor
struct BrowserQuestion {
    // MARK: - Types

    /// What the question's fields hold as a button is pressed.
    struct Entry {
        var text = ""
        var username = ""
        var password = ""
        var savesSignIn = false
    }

    struct Button {
        let title: String
        let isDefault: Bool
        let answersEscape: Bool
        var isDestructive = false
        let press: @MainActor (Entry) -> Void
    }

    /// The fields of a sign-in, and the Space it can be saved in, or nil when
    /// it can't be.
    struct SignIn {
        let suggestedUsername: String
        let savingSpaceName: String?
    }

    // MARK: - Variables

    let title: String
    let paragraphs: [String]
    var warns = false
    /// Whether Crest comes forward with it, as it holds up leaving or quitting.
    var comesForward = false
    /// What the question's one text field starts with, or nil without one.
    var text: String?
    var signIn: SignIn?
    let buttons: [Button]

    /// The button that answers for the person when the question can't be shown.
    var declining: Button? { buttons.first(where: \.answersEscape) ?? buttons.first }
}

// MARK: - The core's questions

extension BrowserQuestion {
    /// A question the core lists, whose buttons send `send` their answers. Nil
    /// for one shown elsewhere, and for a sign-in, which its page asks once it
    /// has tried the saved one.
    init?(_ waiting: WaitingQuestion, send: @escaping @MainActor (any Intent) -> Void) {
        switch waiting.surface {
        case .buttonPrompt(let prompt):
            self.init(prompt.display, comesForward: waiting.comesForward, text: nil, send: send)
        case .scriptTextPrompt(let prompt):
            self.init(prompt.display, comesForward: waiting.comesForward, text: prompt.defaultText, send: send)
        case .signInPrompt, .anchoredPermissionPrompt, .fileDestinationPrompt, .extensionConsentPrompt:
            return nil
        }
    }

    private init(
        _ display: PromptDisplay, comesForward: Bool, text: String?, send: @escaping @MainActor (any Intent) -> Void
    ) {
        self.init(
            title: display.title, paragraphs: display.paragraphs, warns: display.warns, comesForward: comesForward,
            text: text,
            buttons: display.actions.map { action in
                Button(
                    title: action.title, isDefault: action.isDefault, answersEscape: action.answersEscape,
                    isDestructive: action.isDestructive
                ) { entry in
                    action.move.perform(on: BrowserQuestionAnswering(entry: entry, send: send))
                }
            })
    }

    /// The question whether to save a file, whose buttons only choose.
    init(_ display: PromptDisplay, answer: @escaping @MainActor (_ approved: Bool) -> Void) {
        self.init(
            title: display.title, paragraphs: display.paragraphs, warns: display.warns,
            buttons: display.actions.map { action in
                Button(title: action.title, isDefault: action.isDefault, answersEscape: action.answersEscape) { _ in
                    answer(!action.answersEscape)
                }
            })
    }

    /// The question whether to send a form again.
    init(_ prompt: FormResubmissionPrompt, answer: @escaping @MainActor (_ sends: Bool) -> Void) {
        self.init(
            title: prompt.title, paragraphs: [prompt.detail], warns: true, comesForward: true,
            buttons: prompt.buttons.map { button in
                Button(
                    title: button.title, isDefault: button.isDefault, answersEscape: button.answersEscape,
                    isDestructive: button.sends
                ) { _ in answer(button.sends) }
            })
    }

    /// The question whether to open another app.
    init(_ prompt: ExternalApplicationPrompt, answer: @escaping @MainActor (ExternalApplicationChoice) -> Void) {
        self.init(
            title: prompt.title, paragraphs: [prompt.detail],
            buttons: prompt.buttons.map { button in
                Button(title: button.title, isDefault: button.isDefault, answersEscape: button.answersEscape) { _ in
                    answer(button.choice)
                }
            })
    }

    /// A server's sign-in for the Space `spaceName`, as its page asks it.
    init(
        _ prompt: BrowserHTTPAuthenticationPrompt, spaceName: String,
        answer: @escaping @MainActor (BrowserHTTPAuthenticationPromptResponse?) -> Void
    ) {
        let descriptor = prompt.descriptor
        var paragraphs: [String] = []
        if let realm = descriptor.realm, !realm.isEmpty { paragraphs.append(PromptLabel.realm.formatted(realm)) }
        paragraphs.append((prompt.allowsSaving ? PromptLabel.signInKept : .signInNotKept).formatted(spaceName))
        if descriptor.previousFailureCount > 0 {
            paragraphs.append(String(localized: PromptLabel.credentialsRejected.text))
        }
        if !descriptor.isSecureTransport { paragraphs.append(String(localized: PromptLabel.insecureSignIn.text)) }
        self.init(
            title: PromptLabel.signInSource.formatted(descriptor.source), paragraphs: paragraphs,
            warns: !descriptor.isSecureTransport,
            signIn: SignIn(
                suggestedUsername: prompt.suggestedUsername ?? "",
                savingSpaceName: prompt.allowsSaving ? spaceName : nil),
            buttons: [
                Button(title: String(localized: PromptLabel.signIn.text), isDefault: true, answersEscape: false) {
                    answer(
                        BrowserHTTPAuthenticationPromptResponse(
                            username: $0.username, password: $0.password, shouldSave: $0.savesSignIn))
                },
                Button(title: String(localized: PromptLabel.cancel.text), isDefault: false, answersEscape: true) { _ in
                    answer(nil)
                },
            ])
    }
}

/// Makes the move of a pressed button, with what the question's fields hold.
@MainActor
private struct BrowserQuestionAnswering: PromptMovePerformer {
    let entry: BrowserQuestion.Entry
    let send: @MainActor (any Intent) -> Void

    func promptCommitMove(_ move: PromptCommitMove) { send(move.intent) }

    func promptSubmitTextMove(_ move: PromptSubmitTextMove) {
        send(AnswerScriptDialog(promptID: move.promptID, accepted: true, text: entry.text))
    }

    /// The question closes and nothing is sent.
    func promptDismissMove(_: PromptDismissMove) {}

    // The page's sign-in, Site Controls and the install review answer these.

    func promptSubmitSignInMove(_: PromptSubmitSignInMove) {}
    func promptSubmitPermissionMove(_: PromptSubmitPermissionMove) {}
    func promptSubmitConsentMove(_: PromptSubmitConsentMove) {}
}
