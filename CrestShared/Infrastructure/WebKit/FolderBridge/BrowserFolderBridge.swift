import Foundation
import WebKit

/// Which pages may mount folders through Crest: the main frame of a page of
/// an origin the person allowed, the same origins Crest's network bridge
/// serves.
struct BrowserFolderAccess: Equatable, Sendable {
    // MARK: - Static Variables

    /// What the person chose, which stays on this device.
    static var current: Self { Self(pages: DevToolsAllowedPages.current.origins) }

    // MARK: - Variables

    /// The origins whose pages may use it, each `scheme://host[:port]`.
    let pages: Set<String>

    // MARK: - Actions - Access

    /// Whether a document from `pageURL` is offered the bridge at all.
    func offers(toPage pageURL: URL?) -> Bool {
        pageURL?.devToolsOrigin.map(pages.contains) ?? false
    }

    /// Whether a call from a frame at `frameOrigin`, in a page showing
    /// `pageURL`, gets through: only the page's own main frame does.
    func allows(frame frameOrigin: String, isMainFrame: Bool, inPage pageURL: URL?) -> Bool {
        isMainFrame && offers(toPage: pageURL) && pageURL?.devToolsOrigin == frameOrigin
    }
}

/// `crestFolders`, in the main frame of a page of an allowed origin: folders
/// the person picks in the system's folder picker, which the page mounts
/// with slicc-kernel's `hostfs` protocol, since WebKit has no
/// `showDirectoryPicker()`. `pick()` asks for a folder and grants it to the
/// page's origin in its Space; `connect(source)` answers a `HostfsTransport`
/// over it; `forget(source)` drops the grant. What a message claims says
/// nothing about who sent it, so every call is judged by the origin WebKit
/// reports for the sending frame, and refused once the page went private or
/// its Space locked.
@MainActor
final class BrowserFolderBridge: NSObject, WKScriptMessageHandlerWithReply {
    // MARK: - Types

    /// One call a page makes, which answers itself with what the page's
    /// promise resolves with.
    private protocol Call: Decodable {
        @MainActor func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
    }

    /// `{pick: {}}`: shows the folder picker, and answers the folder the
    /// person picked, `{source, name}`, or null.
    private struct Pick: Call {
        struct Picked: Encodable {
            let source: String
            let name: String
        }

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            guard !bridge.isPicking else { throw BrowserFolderFailure(errno: EBUSY) }
            bridge.isPicking = true
            defer { bridge.isPicking = false }
            guard let url = await bridge.pickFolder() else { return Picked?.none }
            guard bridge.mayUse() else { throw .unavailable }
            do {
                let grant = try bridge.grants.grant(url, profileID: bridge.profileID, origin: origin)
                return Picked(source: grant.source, name: grant.name)
            } catch {
                throw BrowserFolderFailure(errno: EIO)
            }
        }
    }

    /// `{connect: {source, readonly}}`: opens a granted folder, and answers
    /// `{connection, capabilities}`.
    private struct Connect: Call {
        struct Connected: Encodable {
            let connection: String
            let capabilities: BrowserFolderConnection.Capabilities
        }

        let source: String
        let readonly: Bool?

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            guard bridge.connections.count < BrowserFolderBridge.mostConnections else {
                throw BrowserFolderFailure(errno: EMFILE)
            }
            let url = try bridge.grants.url(of: source, profileID: bridge.profileID, origin: origin)
            let connection: BrowserFolderConnection
            do {
                connection = try BrowserFolderConnection(url: url, readonly: readonly ?? false)
            } catch {
                throw .unreachable
            }
            let id = UUID().uuidString.lowercased()
            bridge.connections[id] = connection
            return Connected(connection: id, capabilities: connection.capabilities)
        }
    }

    /// `{call: {connection, op, …}}`: one hostfs operation.
    private struct Invoke: Call {
        private enum Key: String, CodingKey {
            case connection, op
        }

        let connection: String
        let operation: any BrowserFolderOperation

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            connection = try container.decode(String.self, forKey: .connection)
            let op = try container.decode(String.self, forKey: .op)
            guard let kind = BrowserFolderBridge.operations[op] else {
                throw DecodingError.dataCorruptedError(forKey: .op, in: container, debugDescription: "Unknown op")
            }
            operation = try kind.init(from: decoder)
        }

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            try await bridge.connection(connection).perform(operation)
        }
    }

    /// `{read: {connection, fh, offset, size, ifMatch?}}`: the bytes, base64.
    private struct Read: Call {
        let connection: String
        let fh: Int
        let offset: Int64
        let size: Int
        let ifMatch: String?

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            let bytes = try await bridge.connection(connection).read(fh, offset: offset, size: size, ifMatch: ifMatch)
            return bytes.base64EncodedString()
        }
    }

    /// `{write: {connection, fh, offset, bytes}}`: writes the bytes, base64.
    private struct Write: Call {
        let connection: String
        let fh: Int
        let offset: Int64
        let bytes: String

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            guard bytes.utf8.count <= (BrowserFolderConnection.maxIo + 2) / 3 * 4,
                let data = Data(base64Encoded: bytes)
            else { throw .invalid }
            try await bridge.connection(connection).write(fh, offset: offset, bytes: data)
            return BrowserFolderAnswer.Empty()
        }
    }

    /// `{watch: {connection, cursor?}}`: without a cursor, opens the watch
    /// and answers `{cursor, events: []}`; with one, waits for the changes
    /// after it, or a ping. Null once the connection closed.
    private struct Watch: Call {
        let connection: String
        let cursor: Int?

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            try await bridge.connection(connection).changes.next(after: cursor)
        }
    }

    /// `{close: {connection}}`: closes the connection and every file it holds
    /// open.
    private struct Close: Call {
        let connection: String

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            await bridge.connections.removeValue(forKey: connection)?.close()
            return BrowserFolderAnswer.Empty()
        }
    }

    /// `{forget: {source}}`: drops the page's grant of a folder.
    private struct Forget: Call {
        let source: String

        func answer(in bridge: BrowserFolderBridge, origin: String) async throws(BrowserFolderFailure)
            -> any Encodable
        {
            bridge.grants.forget(source, profileID: bridge.profileID, origin: origin)
            return BrowserFolderAnswer.Empty()
        }
    }

    private struct Message: Decodable {
        private enum Key: String, CodingKey {
            case pick, connect, call, read, write, watch, close, forget
        }

        let call: any Call

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            let given: [(any Call)?] = [
                try container.decodeIfPresent(Pick.self, forKey: .pick),
                try container.decodeIfPresent(Connect.self, forKey: .connect),
                try container.decodeIfPresent(Invoke.self, forKey: .call),
                try container.decodeIfPresent(Read.self, forKey: .read),
                try container.decodeIfPresent(Write.self, forKey: .write),
                try container.decodeIfPresent(Watch.self, forKey: .watch),
                try container.decodeIfPresent(Close.self, forKey: .close),
                try container.decodeIfPresent(Forget.self, forKey: .forget),
            ]
            let calls = given.compactMap { $0 }
            guard calls.count == 1, let call = calls.first else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "One call"))
            }
            self.call = call
        }
    }

    // MARK: - Static Variables

    static let name = "crestFolders"
    /// The most connections a page keeps open at once.
    private static let mostConnections = 64
    /// The hostfs operations, by the name the protocol gives each.
    private nonisolated static let operations: [String: any BrowserFolderOperation.Type] = [
        "stat": BrowserFolderStat.self, "list": BrowserFolderList.self, "mkdir": BrowserFolderMakeDirectory.self,
        "rmdir": BrowserFolderRemoveDirectory.self, "unlink": BrowserFolderUnlink.self,
        "rename": BrowserFolderRename.self, "symlink": BrowserFolderSymlink.self,
        "readlink": BrowserFolderReadLink.self, "setattr": BrowserFolderSetAttr.self,
        "statfs": BrowserFolderStatfs.self, "open": BrowserFolderOpen.self, "release": BrowserFolderRelease.self,
    ]

    /// Defines `crestFolders` in a page that has the handler, and raises
    /// `crestfolders` on it. A page without the handler gets nothing.
    static let pageScript = #"""
        (() => {
          if (globalThis.crestFolders) return;
          const handler = () => globalThis.webkit?.messageHandlers?.crestFolders;
          if (!handler()) return;
          const failed = ({ code = 'EIO', message = code } = {}) =>
            Object.assign(new Error(`Crest: ${message}`), { code });
          const post = async (message) => {
            const target = handler();
            if (!target) throw failed({ code: 'ENOTCONN', message: "this page can't use folders right now" });
            let answer;
            try {
              answer = await target.postMessage(message);
            } catch (error) {
              throw failed({ message: error?.message ?? String(error) });
            }
            if (answer?.error) throw failed(answer.error);
            return answer?.value ?? null;
          };
          const decode = (text) => {
            const raw = atob(text);
            const bytes = new Uint8Array(raw.length);
            for (let i = 0; i < raw.length; i += 1) bytes[i] = raw.charCodeAt(i);
            return bytes;
          };
          const encode = (bytes) => {
            let raw = '';
            for (let i = 0; i < bytes.length; i += 0x8000) {
              raw += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
            }
            return btoa(raw);
          };
          class Transport {
            #gone;
            constructor(connection, capabilities) {
              this.token = connection;
              this.capabilities = Object.freeze({ ...capabilities });
              this.maxIo = capabilities.maxIo;
            }
            get gone() {
              return this.#gone !== undefined;
            }
            retire(why) {
              if (this.#gone !== undefined) return;
              this.#gone = why;
              post({ close: { connection: this.token } }).catch(() => undefined);
            }
            #live() {
              if (this.#gone !== undefined) throw failed({ code: 'ENOTCONN', message: this.#gone });
            }
            async call(op, body = {}) {
              this.#live();
              return post({ call: { ...body, op, connection: this.token } });
            }
            async read(fh, offset, size, ifMatch) {
              this.#live();
              const read = { connection: this.token, fh, offset, size };
              if (ifMatch !== undefined) read.ifMatch = ifMatch;
              return decode(await post({ read }));
            }
            async write(fh, offset, bytes) {
              this.#live();
              await post({ write: { connection: this.token, fh, offset, bytes: encode(bytes) } });
            }
            async watch(signal, onEvent, onOpen = () => undefined) {
              this.#live();
              const ended = () => this.retire("the folder's watch ended");
              signal.addEventListener('abort', ended, { once: true });
              try {
                let { cursor } = await post({ watch: { connection: this.token } });
                onOpen();
                while (!signal.aborted && this.#gone === undefined) {
                  const batch = await post({ watch: { connection: this.token, cursor } });
                  if (batch === null || signal.aborted) break;
                  cursor = batch.cursor;
                  for (const event of batch.events) onEvent(event);
                }
              } catch (error) {
                if (!signal.aborted) throw failed({ code: 'ENOTCONN', message: error?.message });
              } finally {
                signal.removeEventListener('abort', ended);
                ended();
              }
            }
          }
          const pick = () => post({ pick: {} });
          const connect = async (source, { readonly = false } = {}) => {
            const { connection, capabilities } = await post({ connect: { source: String(source), readonly } });
            return new Transport(connection, capabilities);
          };
          const forget = async (source) => {
            await post({ forget: { source: String(source) } });
          };
          Object.defineProperty(globalThis, 'crestFolders', {
            configurable: true,
            value: Object.freeze({ pick, connect, forget }),
          });
          dispatchEvent(new Event('crestfolders'));
        })();
        void 0;
        """#

    // MARK: - Variables

    private weak var controller: WKUserContentController?
    /// The profile of the page's Space, which its grants belong to.
    private let profileID: UUID
    /// Whether the page may use it at all: not private, and in an unlocked
    /// Space.
    private let mayUse: @MainActor () -> Bool
    /// Shows the system's folder picker, and answers the folder picked.
    private let pickFolder: @MainActor () async -> URL?
    private let grants: BrowserFolderGrants
    private var connections: [String: BrowserFolderConnection] = [:]
    private var isPicking = false
    private var isOffered = false
    private var hasPageScript = false

    // MARK: - Initializers

    init(
        controller: WKUserContentController, profileID: UUID, grants: BrowserFolderGrants = .shared,
        mayUse: @escaping @MainActor () -> Bool, pickFolder: @escaping @MainActor () async -> URL?
    ) {
        self.controller = controller
        self.profileID = profileID
        self.grants = grants
        self.mayUse = mayUse
        self.pickFolder = pickFolder
    }

    // MARK: - Actions - Documents

    /// Offers the bridge before a document from `url` starts, so its first
    /// scripts find `crestFolders`. It only ever offers: the document on
    /// screen keeps what it has until another commits.
    func prepare(for url: URL?) {
        guard mayUse(), BrowserFolderAccess.current.offers(toPage: url) else { return }
        offer()
    }

    /// A new document committed in `webView`: the folders the last one opened
    /// close, and the new one is offered the bridge, or it is taken away.
    func documentCommitted(in webView: WKWebView) {
        closeConnections()
        refresh(in: webView)
    }

    /// Offers the bridge to the document `webView` shows, defining
    /// `crestFolders` in it if it started without, or takes it away.
    func refresh(in webView: WKWebView) {
        guard mayUse(), BrowserFolderAccess.current.offers(toPage: webView.url) else {
            withdraw()
            return
        }
        offer()
        webView.evaluateJavaScript(Self.pageScript, completionHandler: nil)
    }

    /// Takes the bridge away, and closes every folder it opened.
    func withdraw() {
        if isOffered {
            controller?.removeScriptMessageHandler(forName: Self.name, contentWorld: .page)
            isOffered = false
        }
        closeConnections()
    }

    private func offer() {
        guard !isOffered, let controller else { return }
        if !hasPageScript {
            controller.addUserScript(
                WKUserScript(
                    source: Self.pageScript, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
            hasPageScript = true
        }
        controller.addScriptMessageHandler(self, contentWorld: .page, name: Self.name)
        isOffered = true
    }

    private func closeConnections() {
        let closing = connections.values
        connections.removeAll()
        for connection in closing { Task { await connection.close() } }
    }

    // MARK: - Actions - Messages

    func userContentController(
        _: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let sender = message.frameInfo.securityOrigin
        let scheme = sender.protocol
        let origin = sender.port == 0 ? "\(scheme)://\(sender.host)" : "\(scheme)://\(sender.host):\(sender.port)"
        guard message.world === WKContentWorld.page,
            BrowserFolderAccess.current.allows(
                frame: origin, isMainFrame: message.frameInfo.isMainFrame, inPage: message.webView?.url)
        else { return (["error": BrowserFolderFailure.denied.answer], nil) }
        guard mayUse() else { return (["error": BrowserFolderFailure.unavailable.answer], nil) }
        guard let body = message.body as? [String: Any],
            let data = try? JSONSerialization.data(withJSONObject: body),
            let call = try? JSONDecoder().decode(Message.self, from: data).call
        else { return (["error": BrowserFolderFailure.invalid.answer], nil) }
        do {
            let value = try await call.answer(in: self, origin: origin)
            return (["value": try Self.foundationValue(of: value)], nil)
        } catch let failure as BrowserFolderFailure {
            return (["error": failure.answer], nil)
        } catch {
            return (["error": BrowserFolderFailure(errno: EIO).answer], nil)
        }
    }

    /// The open connection `id`.
    private func connection(_ id: String) throws(BrowserFolderFailure) -> BrowserFolderConnection {
        guard let connection = connections[id] else { throw .gone }
        return connection
    }

    /// `value` as the property-list objects a script message reply carries.
    private static func foundationValue(of value: any Encodable) throws -> Any {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
    }
}
