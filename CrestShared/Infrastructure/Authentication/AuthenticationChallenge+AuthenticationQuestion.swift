import Foundation

extension BrowserAuthenticationChallenge {
    /// The challenge the core's question about a server's sign-in describes,
    /// whichever engine asked it; nil when its address names no origin.
    init?(_ question: AuthenticationQuestion) {
        guard let url = URL(string: question.url),
            let origin = CredentialOrigin(securityProtocol: url.scheme ?? "", host: question.host, port: question.port)
        else { return nil }
        let realm = question.realm.flatMap { $0.isEmpty ? nil : $0 }
        let method: AuthenticationMethod
        let scope: BrowserCredentialScope
        switch question.scheme {
        case .basic:
            method = .httpBasic
            scope = .httpBasic(realm: realm)
        case .digest:
            method = .httpDigest
            scope = .httpDigest(realm: realm)
        case .ntlm:
            method = .httpNtlm
            scope = .httpNTLM
        }
        let previousFailures = question.previousFailures
        self.init(
            authenticationMethod: method,
            isProxy: question.isProxy,
            previousFailureCount: previousFailures,
            protectionSpace: BrowserHTTPAuthenticationProtectionSpace(origin: origin, credentialScope: scope),
            descriptor: BrowserHTTPAuthenticationDescriptor(
                source: AuthenticationSource.label(
                    host: question.host, port: question.port, scheme: url.scheme, emptyHostLabel: ProductIdentity.name),
                realm: realm,
                isSecureTransport: origin.isSecure,
                previousFailureCount: previousFailures),
            proposedUsername: nil,
            hasSystemCredential: false)
    }
}
