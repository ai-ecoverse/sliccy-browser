import Foundation

extension ListedPassword {
    /// A saved login as the core searches and orders a list of them, with the
    /// notes kept beside it and what the core found wrong with its password.
    init(_ descriptor: CredentialDescriptor, notes: String?, concerns: [PasswordConcern]) {
        self.init(
            id: descriptor.id, origin: descriptor.origin, sites: descriptor.sites, username: descriptor.username,
            displayName: descriptor.displayName, notes: notes, authentication: descriptor.scope.settingsLabel,
            concerns: concerns, updatedAt: descriptor.updatedAt.timeIntervalSince1970,
            lastUsedAt: descriptor.lastUsedAt?.timeIntervalSince1970,
            passwordChangedAt: descriptor.passwordChangedAt?.timeIntervalSince1970)
    }
}
