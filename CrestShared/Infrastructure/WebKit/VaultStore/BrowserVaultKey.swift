import CryptoKit
import Foundation
import Security

/// The key a vault origin seals its values with in a Space. Crest makes it and
/// keeps it as a device-only Keychain item, readable only while the device is
/// unlocked, and never hands it out: a vault asks Crest to seal and to open,
/// and learns only the key's id, which tells it whether what it sealed before
/// was sealed under this key. What Crest seals is bound to its Space and origin
/// as well as to what the vault binds, so one origin or Space never opens
/// another's.
struct BrowserVaultKey: Sendable {
    // MARK: - Types

    /// Why a call fails, with the refusal the page gets for it.
    struct Failure: Error, Equatable {
        /// More than one seal or open takes.
        static let tooLarge = Failure(refusal: .tooBig)
        /// Not sealed under the origin's key, in its Space, with that binding.
        static let unopenable = Failure(refusal: .invalid)

        let refusal: BrowserVaultRefusal
        var status: OSStatus?

        /// The Keychain refused, as it does while the device is locked.
        static func keychain(_ status: OSStatus) -> Failure {
            Failure(refusal: .unavailable, status: status)
        }
    }

    private struct Held {
        let key: SymmetricKey
        let id: String
    }

    // MARK: - Static Variables

    /// The most one seal or open takes or gives back.
    static let maximumBytes = 1024 * 1024
    /// What a sealed box adds to its contents: the nonce and the tag.
    static let sealingBytes = 12 + 16
    static let service = ProductContainer.deviceKeychainItem("com.pauldavis.crest.vault-key")
    private static let keyBytes = 32
    private static let idBytes = 16

    // MARK: - Variables

    private let keychain: any SecurityCredentialKeychainClient

    // MARK: - Initializers

    init(keychain: any SecurityCredentialKeychainClient = SystemSecurityCredentialKeychainClient()) {
        self.keychain = keychain
    }

    // MARK: - Actions - Key

    /// The id of the origin's key in the Space, which is made now if there is
    /// none.
    func ensure(profileID: UUID, origin: String) throws(Failure) -> String {
        try held(profileID: profileID, origin: origin, making: true).id
    }

    /// Forgets every vault key a Space kept.
    func removeAll(profileID: UUID) {
        _ = keychain.delete([
            kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service,
            kSecAttrGeneric: Self.space(profileID), kSecUseDataProtectionKeychain: true,
        ])
    }

    // MARK: - Actions - Sealing

    /// `plain` sealed with AES-GCM under the origin's key and a fresh nonce, as
    /// nonce, ciphertext and tag, bound to `binding` and to the Space and origin.
    func seal(_ plain: Data, binding: Data, profileID: UUID, origin: String) throws(Failure) -> Data {
        guard plain.count <= Self.maximumBytes else { throw .tooLarge }
        let key = try held(profileID: profileID, origin: origin, making: true).key
        let context = Self.context(profileID: profileID, origin: origin) + binding
        guard let combined = try? AES.GCM.seal(plain, using: key, authenticating: context).combined else {
            throw .unopenable
        }
        return combined
    }

    /// What `seal` sealed with the same binding, Space and origin.
    func open(_ sealed: Data, binding: Data, profileID: UUID, origin: String) throws(Failure) -> Data {
        guard sealed.count <= Self.maximumBytes + Self.sealingBytes else { throw .tooLarge }
        let key = try held(profileID: profileID, origin: origin, making: false).key
        let context = Self.context(profileID: profileID, origin: origin) + binding
        guard let box = try? AES.GCM.SealedBox(combined: sealed),
            let plain = try? AES.GCM.open(box, using: key, authenticating: context)
        else { throw .unopenable }
        return plain
    }

    // MARK: - Actions - Keychain

    private static func space(_ profileID: UUID) -> Data {
        Data(profileID.uuidString.utf8)
    }

    /// Binds what an origin seals to its Space and origin, so a Space or origin
    /// can't open what another sealed.
    private static func context(profileID: UUID, origin: String) -> Data {
        Data("crest-vault-key/1\0\(profileID.uuidString)\0\(origin)\0".utf8)
    }

    private func query(profileID: UUID, origin: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service,
            kSecAttrAccount: "\(profileID.uuidString) \(origin)", kSecUseDataProtectionKeychain: true,
        ]
    }

    /// The item holds the key and then its id.
    private func held(profileID: UUID, origin: String, making: Bool) throws(Failure) -> Held {
        var lookup = query(profileID: profileID, origin: origin)
        lookup[kSecReturnData] = true
        let found = keychain.copyMatching(lookup)
        if found.status == errSecSuccess, let data = found.result as? Data {
            guard data.count == Self.keyBytes + Self.idBytes else { throw .keychain(errSecDecode) }
            return Held(
                key: SymmetricKey(data: data.prefix(Self.keyBytes)),
                id: data.suffix(Self.idBytes).map { String(format: "%02x", $0) }.joined())
        }
        guard found.status == errSecItemNotFound else { throw .keychain(found.status) }
        guard making else { throw .unopenable }

        let key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let id = SymmetricKey(size: SymmetricKeySize(bitCount: Self.idBytes * 8)).withUnsafeBytes { Data($0) }
        var item = query(profileID: profileID, origin: origin)
        item[kSecValueData] = key + id
        item[kSecAttrGeneric] = Self.space(profileID)
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        item[kSecAttrSynchronizable] = false
        let added = keychain.add(item)
        // Another document of the origin made it first.
        if added == errSecDuplicateItem { return try held(profileID: profileID, origin: origin, making: false) }
        guard added == errSecSuccess else { throw .keychain(added) }
        return Held(key: SymmetricKey(data: key), id: id.map { String(format: "%02x", $0) }.joined())
    }
}
