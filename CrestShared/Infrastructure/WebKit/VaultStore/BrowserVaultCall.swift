import Foundation

/// One call a vault document posts to `crestVaultStore`, decoded from what it
/// posted. Each kind answers itself; values cross as strings, bytes as base64.
protocol BrowserVaultCall: Decodable, Sendable {
    /// The reply, nil being JavaScript's null.
    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
}

extension BrowserVaultCall {
    // MARK: - Actions - Decoding

    static func decoded(from data: Data) throws -> any BrowserVaultCall {
        try JSONDecoder().decode(Self.self, from: data)
    }

    /// The bytes `text` holds as base64, refused above `limit` before they
    /// are decoded.
    func bytes(_ text: String, limit: Int) throws(BrowserVaultRefusal) -> Data {
        guard text.utf8.count <= (limit + 2) / 3 * 4 else { throw .tooBig }
        guard let data = Data(base64Encoded: text) else { throw .invalid }
        return data
    }
}

/// `{op: "get", key}`: the entry's string, or null.
struct BrowserVaultGet: BrowserVaultCall {
    let key: String

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { return try store.value(for: key, profileID: profileID, origin: origin) } catch { throw .unavailable }
    }
}

/// `{op: "put", key, value}`: true once it is kept.
struct BrowserVaultPut: BrowserVaultCall {
    let key: String
    let value: String

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { try store.set(value, for: key, profileID: profileID, origin: origin) } catch { throw .unavailable }
        return true
    }
}

/// `{op: "delete", key}`: true once it is gone.
struct BrowserVaultDelete: BrowserVaultCall {
    let key: String

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { try store.remove(key, profileID: profileID, origin: origin) } catch { throw .unavailable }
        return true
    }
}

/// `{op: "list"}`: the keys, sorted.
struct BrowserVaultList: BrowserVaultCall {
    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { return try store.keys(profileID: profileID, origin: origin) } catch { throw .unavailable }
    }
}

/// `{op: "update", entries}`: puts each entry whose value is a string and
/// deletes each whose value is null, all or none; true once they are kept.
struct BrowserVaultUpdate: BrowserVaultCall {
    let entries: [String: String?]

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { try store.update(entries, profileID: profileID, origin: origin) } catch { throw .unavailable }
        return true
    }
}

/// `{op: "keyEnsure"}`: the id of the origin's key, made now if it has none.
/// No call answers the key itself.
struct BrowserVaultKeyEnsure: BrowserVaultCall {
    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        do { return try store.vaultKey.ensure(profileID: profileID, origin: origin) } catch { throw error.refusal }
    }
}

/// `{op: "seal", value, ad}`: `value`, sealed under the origin's key and bound
/// to `ad`, as nonce, ciphertext and tag.
struct BrowserVaultSeal: BrowserVaultCall {
    let value: String
    let ad: String

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        let plain = try bytes(value, limit: BrowserVaultKey.maximumBytes)
        let binding = try bytes(ad, limit: BrowserVaultKey.maximumBytes)
        do {
            return try store.vaultKey.seal(plain, binding: binding, profileID: profileID, origin: origin)
                .base64EncodedString()
        } catch { throw error.refusal }
    }
}

/// `{op: "open", value, ad}`: what `seal` sealed with the same `ad`.
struct BrowserVaultOpen: BrowserVaultCall {
    let value: String
    let ad: String

    func answer(from store: BrowserVaultStore, profileID: UUID, origin: String) throws(BrowserVaultRefusal)
        -> (any Sendable)?
    {
        let sealed = try bytes(value, limit: BrowserVaultKey.maximumBytes + BrowserVaultKey.sealingBytes)
        let binding = try bytes(ad, limit: BrowserVaultKey.maximumBytes)
        do {
            return try store.vaultKey.open(sealed, binding: binding, profileID: profileID, origin: origin)
                .base64EncodedString()
        } catch { throw error.refusal }
    }
}
