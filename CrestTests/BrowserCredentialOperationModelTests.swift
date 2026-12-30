import Foundation
import XCTest

@testable import Crest

@MainActor
final class BrowserCredentialOperationModelTests: XCTestCase {
    func testStrongPasswordOperationDoesNotFillWhenSavingFails() async {
        let model = BrowserStrongPasswordOperationModel()
        var filled = false

        await model.generateSaveAndFill(
            generate: { "fixed-strong-password" },
            save: { _ in throw TestFailure.expected },
            fill: { _ in filled = true }
        )

        XCTAssertFalse(filled)
        XCTAssertEqual(model.phase, .failedBeforeSave)
    }

    /// A Space that locks while the person authenticates leaves nothing of
    /// the login showing or copied, whichever action asked for it.
    func testALoginStaysHiddenWhenItsSpaceLocksDuringAuthentication() async throws {
        let assignment = BrowserSpaceRuntimeAssignment(spaceID: UUID(), profileID: UUID())
        let origin = try XCTUnwrap(CredentialOrigin(securityProtocol: "https", host: "accounts.crest.test", port: 443))
        let credential = BrowserCredential(
            descriptor: CredentialDescriptor(
                spaceID: assignment.spaceID, origin: origin, username: "member", createdAt: .now),
            password: "secret")
        let actions: [@MainActor (BrowserCredentialDetailModel) async -> Void] = [
            { await $0.toggleReveal() }, { await $0.copy() }, { await $0.beginEditing() }, { await $0.revealExtras() },
        ]
        for (index, action) in actions.enumerated() {
            for locks in [false, true] {
                var isUnlocked = true
                var isCopied = false
                let model = BrowserCredentialDetailModel(
                    descriptor: credential.descriptor,
                    assignment: assignment,
                    isAssignmentCurrent: { _ in isUnlocked },
                    revealCredential: { _, _, _ in
                        isUnlocked = !locks
                        return credential
                    },
                    readExtras: { _, _ in BrowserCredentialExtras(notes: "In the safe.", codeLink: nil) },
                    writeClipboard: { _ in
                        isCopied = true
                        return true
                    })

                await action(model)

                let shows =
                    model.visiblePassword != nil || model.draft != nil || model.revealedExtras != nil
                    || model.copyExpiration != nil || isCopied
                XCTAssertEqual(shows, !locks, "Action \(index)")
                XCTAssertFalse(model.isAuthenticating, "Action \(index)")
            }
        }
    }
}

private enum TestFailure: Error {
    case expected
}
