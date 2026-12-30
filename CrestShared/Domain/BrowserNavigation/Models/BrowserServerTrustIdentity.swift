import Foundation

/// A certificate a server sent, with the host and port it sent it for.
struct BrowserServerTrustIdentity: Hashable, Sendable {
    // MARK: - Variables

    let host: String
    let port: Int
    let certificateSHA256: String

    // MARK: - Initializers

    init(host: String, port: Int, certificateSHA256: String) {
        self.host = host.lowercased()
        self.port = port
        self.certificateSHA256 = certificateSHA256.uppercased()
    }

    // MARK: - Actions - Matching

    /// Whether the server at `url` sent the certificate: the address names the
    /// host and port it was sent for.
    func wasSent(by url: URL) -> Bool {
        CredentialOrigin(securityProtocol: "https", host: host, port: port)?.matches(url) == true
    }
}
