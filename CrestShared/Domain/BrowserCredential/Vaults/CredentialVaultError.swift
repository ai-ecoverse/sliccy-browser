import Foundation

enum CredentialVaultError: Error, Equatable, Sendable {
    case invalidOrigin
    case missingSpace
    /// The core, or a private window's vault, refuses the use.
    case refused(CredentialRefusal)
    case staleSaveCandidate
    case spaceMismatch(expected: UUID, actual: UUID)
    case malformedStoredCredential
    /// The login a change names is no longer saved.
    case missingCredential
    case atomicReplacementRestoreFailed
    case preferenceUpdateFailed
    /// The portable core could not answer a save decision. Nothing is saved.
    case saveDecisionUnavailable
}
