import Foundation
import WebKit

/// Who may reach a page's vault store: a frame of a vault origin, in a page of
/// an origin the person allowed, or a vault origin's own window that such a page
/// opened in the same Space, as the vault's lock popup is. The page itself is no
/// way in, since an agent runs there and the vault exists to keep values from
/// it, and neither is a vault page the person opened any other way.
struct BrowserVaultAccess: Equatable, Sendable {
    // MARK: - Static Variables

    private static let embeddersKey = ProductContainer.setting("devTools.allowedOrigins")
    private static let vaultsKey = ProductContainer.setting("devTools.vaultOrigins")
    private static let defaultEmbedders = ["https://www.sliccy.ai"]
    private static let defaultVaults = ["https://vault.sliccy.ai"]

    /// What the person allowed, which stays on this device.
    static var current: Self {
        let defaults = UserDefaults.standard
        return Self(
            embedders: Set(defaults.stringArray(forKey: embeddersKey) ?? defaultEmbedders),
            vaults: Set(defaults.stringArray(forKey: vaultsKey) ?? defaultVaults))
    }

    // MARK: - Variables

    let embedders: Set<String>
    let vaults: Set<String>

    // MARK: - Actions - Access

    /// Whether a page at `pageOrigin` may see the store at all.
    func offers(toPage pageOrigin: String?) -> Bool {
        pageOrigin.map(embedders.contains) ?? false
    }

    /// Whether a frame at `frameOrigin`, in a page at `pageOrigin`, may use it.
    func allows(frame frameOrigin: String, inPage pageOrigin: String?) -> Bool {
        offers(toPage: pageOrigin) && vaults.contains(frameOrigin)
    }

    /// Whether `caller` may use the store of the Space whose profile is
    /// `profileID`: as a vault frame in an allowed page, or as a vault origin's
    /// own page, which an allowed page of that Space opened.
    func allows(_ caller: BrowserVaultCaller, inProfile profileID: UUID) -> Bool {
        if allows(frame: caller.origin, inPage: caller.pageOrigin) { return true }
        guard caller.isMainFrame, caller.pageOrigin == caller.origin, vaults.contains(caller.origin),
            let opener = caller.opener
        else { return false }
        return opener.profileID == profileID && offers(toPage: opener.origin)
    }
}

/// What WebKit reports about the document behind a call.
struct BrowserVaultCaller: Equatable, Sendable {
    /// The origin of the frame that posted.
    let origin: String
    let isMainFrame: Bool
    /// The origin of the page the frame is in.
    let pageOrigin: String?
    /// The page that opened the frame's page, for a window another page opened.
    let opener: BrowserVaultOpener?
}

/// How a call fails: the name the page's promise rejects with.
enum BrowserVaultRefusal: String, Error, Sendable {
    case denied = "EACCES"
    case invalid = "EINVAL"
    case unavailable = "EIO"
    case tooBig = "E2BIG"
}

/// `webkit.messageHandlers.crestVaultStore`, in the pages of an allowed origin
/// and the windows they open. What a message claims says nothing about who sent
/// it, so every call is judged by the origin WebKit reports for the sending
/// frame, and by the page that opened its window.
@MainActor
final class BrowserVaultStoreBridge: NSObject, WKScriptMessageHandlerWithReply {
    // MARK: - Types

    private struct Operation: Decodable {
        let op: String
    }

    // MARK: - Static Variables

    static let name = "crestVaultStore"
    private static let calls: [String: any BrowserVaultCall.Type] = [
        "get": BrowserVaultGet.self, "put": BrowserVaultPut.self, "delete": BrowserVaultDelete.self,
        "list": BrowserVaultList.self, "update": BrowserVaultUpdate.self, "keyEnsure": BrowserVaultKeyEnsure.self,
        "seal": BrowserVaultSeal.self, "open": BrowserVaultOpen.self,
    ]

    // MARK: - Variables

    private let store: BrowserVaultStore
    private let profileID: UUID
    /// The call that came last, which the next one waits for.
    private var last: Task<Void, Never>?

    // MARK: - Initializers

    init(profileID: UUID, store: BrowserVaultStore = BrowserVaultStore()) {
        self.profileID = profileID
        self.store = store
    }

    // MARK: - Actions - Messages

    func userContentController(
        _: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let sender = message.frameInfo.securityOrigin
        let scheme = sender.protocol
        let origin = sender.port == 0 ? "\(scheme)://\(sender.host)" : "\(scheme)://\(sender.host):\(sender.port)"
        let caller = BrowserVaultCaller(
            origin: origin, isMainFrame: message.frameInfo.isMainFrame,
            pageOrigin: message.webView?.url?.devToolsOrigin,
            opener: message.webView.flatMap(BrowserVaultOpeners.shared.opener(of:)))
        guard message.world === WKContentWorld.page, BrowserVaultAccess.current.allows(caller, inProfile: profileID)
        else { return (nil, BrowserVaultRefusal.denied.rawValue) }
        guard let body = message.body as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: body),
            let call = Self.call(in: data)
        else { return (nil, BrowserVaultRefusal.invalid.rawValue) }
        switch await enqueue(call, origin: origin).value {
        case .success(let value): return (value ?? NSNull(), nil)
        case .failure(let refusal): return (nil, refusal.rawValue)
        }
    }

    /// Answers `call` off the main actor, since it reads and writes files and
    /// seals, once the calls that came before it are answered: a page's calls
    /// run in the order it posts them.
    func enqueue(_ call: any BrowserVaultCall, origin: String) -> Task<
        Result<(any Sendable)?, BrowserVaultRefusal>, Never
    > {
        let store = store
        let profileID = profileID
        do throws(BrowserVaultRefusal) {
            try store.admit(profileID: profileID)
        } catch {
            return Task { .failure(error) }
        }
        let previous = last
        let answering = Task.detached { () -> Result<(any Sendable)?, BrowserVaultRefusal> in
            await previous?.value
            defer { store.finish(profileID: profileID) }
            return Result { () throws(BrowserVaultRefusal) in
                try call.answer(from: store, profileID: profileID, origin: origin)
            }
        }
        last = Task.detached { _ = await answering.value }
        return answering
    }

    /// The call `data` makes, or nil for one this bridge doesn't answer.
    static func call(in data: Data) -> (any BrowserVaultCall)? {
        guard let op = try? JSONDecoder().decode(Operation.self, from: data).op, let kind = calls[op] else {
            return nil
        }
        return try? kind.decoded(from: data)
    }
}
