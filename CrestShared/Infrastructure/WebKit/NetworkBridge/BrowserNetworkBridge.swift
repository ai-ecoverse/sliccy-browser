import Foundation
import WebKit

/// Which pages may fetch from any site through Crest: the main frame of a
/// page of an origin the person allowed, while they leave the option on. It
/// is on until they turn it off, and Crest remembers that across launches.
struct BrowserNetworkAccess: Equatable, Sendable {
    // MARK: - Static Variables

    private static let isOnKey = ProductContainer.setting("devTools.reachesAnySite")
    private static let pagesKey = ProductContainer.setting("devTools.allowedOrigins")
    private static let defaultPages = ["https://www.sliccy.ai"]

    /// What the person chose, which stays on this device.
    static var current: Self { Self(defaults: .standard) }

    // MARK: - Variables

    let isOn: Bool
    /// The origins whose pages may use it, each `scheme://host[:port]`.
    let pages: Set<String>

    // MARK: - Initializers

    init(isOn: Bool, pages: Set<String>) {
        self.isOn = isOn
        self.pages = pages
    }

    init(defaults: UserDefaults) {
        isOn = defaults.object(forKey: Self.isOnKey) as? Bool ?? true
        pages = Set(defaults.stringArray(forKey: Self.pagesKey) ?? Self.defaultPages)
    }

    // MARK: - Actions - Access

    /// Whether a document from `pageURL` is offered the bridge at all.
    func offers(toPage pageURL: URL?) -> Bool {
        isOn && (pageURL?.devToolsOrigin.map(pages.contains) ?? false)
    }

    /// Whether a call from a frame at `frameOrigin`, in a page showing
    /// `pageURL`, gets through: only the page's own main frame does.
    func allows(frame frameOrigin: String, isMainFrame: Bool, inPage pageURL: URL?) -> Bool {
        isMainFrame && offers(toPage: pageURL) && pageURL?.devToolsOrigin == frameOrigin
    }

    // MARK: - Mutators

    /// Remembers that the person turned the option on or off.
    static func remember(_ isOn: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(isOn, forKey: isOnKey)
    }
}

/// `crestNetwork.fetch(url, init)`, in the main frame of a page of an allowed
/// origin: `fetch` from Crest itself, which no site's CORS rules stop. Like
/// slicc-extension's, it never sends the person's cookies or logins, and
/// sends the headers a page can't set only to the origin the page addressed.
/// What a message claims says nothing about who sent it, so every call is
/// judged by the origin WebKit reports for the sending frame, and refused
/// once the option is off, the page went private or its Space locked.
@MainActor
final class BrowserNetworkBridge: NSObject, WKScriptMessageHandlerWithReply {
    // MARK: - Types

    /// One call a page makes, which answers itself.
    private protocol Call: Decodable {
        @MainActor func answer(in bridge: BrowserNetworkBridge) async -> (Any?, String?)
    }

    /// `{open: {id, url, method, headers, body, redirect}}`: sends a request
    /// and answers with the head of its answer. `body` is base64.
    private struct Open: Call {
        let id: String
        let url: String
        let method: String
        let headers: [[String]]
        let body: String?
        let redirect: String

        var request: URLRequest? {
            guard let address = URL(string: url), ["http", "https"].contains(address.scheme?.lowercased()),
                !method.isEmpty
            else { return nil }
            var request = URLRequest(url: address)
            request.httpMethod = method
            for header in headers {
                guard header.count == 2 else { return nil }
                request.addValue(header[1], forHTTPHeaderField: header[0])
            }
            if let body {
                guard let data = Data(base64Encoded: body) else { return nil }
                request.httpBody = data
            }
            return request
        }

        func answer(in bridge: BrowserNetworkBridge) async -> (Any?, String?) {
            await bridge.open(self)
        }
    }

    /// `{read: {id}}`: the next piece of the body, base64, or null at its end.
    private struct Read: Call {
        let id: String

        func answer(in bridge: BrowserNetworkBridge) async -> (Any?, String?) {
            await bridge.read(id)
        }
    }

    /// `{cancel: {id}}`: ends the request.
    private struct Cancel: Call {
        let id: String

        func answer(in bridge: BrowserNetworkBridge) async -> (Any?, String?) {
            bridge.cancel(id)
        }
    }

    private struct Message: Decodable {
        private enum Key: String, CodingKey {
            case open, read, cancel
        }

        let call: any Call

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            let given: [(any Call)?] = [
                try container.decodeIfPresent(Open.self, forKey: .open),
                try container.decodeIfPresent(Read.self, forKey: .read),
                try container.decodeIfPresent(Cancel.self, forKey: .cancel),
            ]
            let calls = given.compactMap { $0 }
            guard calls.count == 1, let call = calls.first else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "One call"))
            }
            self.call = call
        }
    }

    // MARK: - Static Variables

    static let name = "crestNetwork"
    /// The most requests a page keeps open at once.
    private static let maximumExchanges = 256
    /// Statuses whose answers never have a body, as `fetch` treats them.
    private static let bodiless: Set<Int> = [101, 103, 204, 205, 304]
    private static let denied = "this page may not reach other sites"
    private static let invalid = "the request is not one Crest can send"
    private static let crowded = "the page has too many requests open"

    /// Defines `crestNetwork` in a page that has the handler, and raises
    /// `crestnetwork` on it. A page without the handler gets nothing.
    static let pageScript = #"""
        (() => {
          if (globalThis.crestNetwork) return;
          const handler = () => globalThis.webkit?.messageHandlers?.crestNetwork;
          if (!handler()) return;
          const modes = ['follow', 'error', 'manual'];
          const failed = (error) => new TypeError(`Crest: ${error?.message ?? error}`);
          const post = async (message) => {
            const target = handler();
            if (!target) throw new TypeError('Crest: this page can no longer reach other sites');
            try {
              return await target.postMessage(message);
            } catch (error) {
              throw failed(error);
            }
          };
          const decode = (text) => {
            const raw = atob(text);
            const bytes = new Uint8Array(raw.length);
            for (let i = 0; i < raw.length; i += 1) bytes[i] = raw.charCodeAt(i);
            return bytes;
          };
          const encode = (buffer) => {
            const bytes = new Uint8Array(buffer);
            let raw = '';
            for (let i = 0; i < bytes.length; i += 0x8000) {
              raw += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
            }
            return btoa(raw);
          };
          let next = 0;
          async function fetch(input, init = {}) {
            const source = input instanceof Request ? input : null;
            const redirect = init.redirect ?? source?.redirect ?? 'follow';
            if (!modes.includes(redirect)) throw new TypeError('Crest: unknown redirect mode');
            const signal = init.signal ?? source?.signal;
            signal?.throwIfAborted();
            const url = new URL(source ? source.url : String(input), location.href).href;
            const method = init.method ?? source?.method ?? 'GET';
            const headers = new Headers(init.headers ?? source?.headers);
            const given = init.body !== undefined ? init.body : source?.body ? await source.arrayBuffer() : null;
            const open = { id: String((next += 1)), url, method, headers: [], redirect };
            if (given != null) {
              const serialized = new Response(given);
              const type = serialized.headers.get('content-type');
              if (type && !headers.has('content-type')) headers.set('content-type', type);
              open.body = encode(await serialized.arrayBuffer());
            }
            open.headers = [...headers];
            signal?.throwIfAborted();
            const { id } = open;
            const stop = () => post({ cancel: { id } }).catch(() => undefined);
            const done = () => signal?.removeEventListener('abort', stop);
            signal?.addEventListener('abort', stop, { once: true });
            let head;
            try {
              head = await post({ open });
            } catch (error) {
              done();
              throw signal?.aborted ? signal.reason : error;
            }
            if (!head.body) done();
            const body = head.body
              ? new ReadableStream({
                  async pull(controller) {
                    try {
                      const chunk = await post({ read: { id } });
                      if (chunk === null) {
                        done();
                        controller.close();
                      } else {
                        controller.enqueue(decode(chunk));
                      }
                    } catch (error) {
                      done();
                      controller.error(signal?.aborted ? signal.reason : error);
                    }
                  },
                  cancel() {
                    done();
                    return stop();
                  },
                })
              : null;
            const answered = new Headers();
            for (const [name, value] of head.headers) {
              try {
                answered.append(name, value);
              } catch {}
            }
            let response;
            try {
              response = new Response(body, { status: head.status, headers: answered });
            } catch (error) {
              done();
              stop();
              throw failed(error);
            }
            return Object.defineProperties(response, {
              url: { value: head.url },
              redirected: { value: head.redirected },
            });
          }
          Object.defineProperty(globalThis, 'crestNetwork', {
            configurable: true,
            value: Object.freeze({ fetch }),
          });
          dispatchEvent(new Event('crestnetwork'));
        })();
        void 0;
        """#

    // MARK: - Variables

    private weak var controller: WKUserContentController?
    /// Whether the page may use it at all: not private, and in an unlocked
    /// Space.
    private let mayReach: @MainActor () -> Bool
    private var exchanges: [String: BrowserNetworkExchange] = [:]
    private var isOffered = false
    private var hasPageScript = false

    // MARK: - Initializers

    init(controller: WKUserContentController, mayReach: @escaping @MainActor () -> Bool) {
        self.controller = controller
        self.mayReach = mayReach
    }

    // MARK: - Actions - Documents

    /// Offers the bridge before a document from `url` starts, so its first
    /// scripts find `crestNetwork`. It only ever offers: the document on
    /// screen keeps what it has until another commits.
    func prepare(for url: URL?) {
        guard mayReach(), BrowserNetworkAccess.current.offers(toPage: url) else { return }
        offer()
    }

    /// A new document committed in `webView`: what the last one asked for
    /// ends, and the new one is offered the bridge, or it is taken away.
    func documentCommitted(in webView: WKWebView) {
        endExchanges()
        refresh(in: webView)
    }

    /// Offers the bridge to the document `webView` shows, defining
    /// `crestNetwork` in it if it started without, or takes it away.
    func refresh(in webView: WKWebView) {
        guard mayReach(), BrowserNetworkAccess.current.offers(toPage: webView.url) else {
            withdraw()
            return
        }
        offer()
        webView.evaluateJavaScript(Self.pageScript, completionHandler: nil)
    }

    /// Takes the bridge away, and ends every request it made.
    func withdraw() {
        if isOffered {
            controller?.removeScriptMessageHandler(forName: Self.name, contentWorld: .page)
            isOffered = false
        }
        endExchanges()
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

    private func endExchanges() {
        for exchange in exchanges.values { exchange.cancel() }
        exchanges.removeAll()
    }

    // MARK: - Actions - Messages

    func userContentController(
        _: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let sender = message.frameInfo.securityOrigin
        let scheme = sender.protocol
        let origin = sender.port == 0 ? "\(scheme)://\(sender.host)" : "\(scheme)://\(sender.host):\(sender.port)"
        guard message.world === WKContentWorld.page, mayReach(),
            BrowserNetworkAccess.current.allows(
                frame: origin, isMainFrame: message.frameInfo.isMainFrame, inPage: message.webView?.url)
        else { return (nil, Self.denied) }
        guard let body = message.body as? [String: Any],
            let data = try? JSONSerialization.data(withJSONObject: body),
            let call = try? JSONDecoder().decode(Message.self, from: data).call
        else { return (nil, Self.invalid) }
        return await call.answer(in: self)
    }

    private func open(_ call: Open) async -> (Any?, String?) {
        guard exchanges[call.id] == nil, let request = call.request,
            let redirect = BrowserNetworkRedirect(named: call.redirect)
        else { return (nil, Self.invalid) }
        guard exchanges.count < Self.maximumExchanges else { return (nil, Self.crowded) }
        let exchange = BrowserNetworkSession.shared.exchange(for: request, redirect: redirect)
        exchanges[call.id] = exchange
        do {
            let head = try await exchange.head()
            let hasBody = request.httpMethod?.uppercased() != "HEAD" && !Self.bodiless.contains(head.status)
            if !hasBody { forget(call.id, exchange) }
            let answer: [String: Any] = [
                "status": head.status, "headers": head.headers, "url": head.url, "redirected": head.redirected,
                "body": hasBody,
            ]
            return (answer, nil)
        } catch {
            forget(call.id, exchange)
            return (nil, BrowserNetworkExchange.Failure(error).message)
        }
    }

    private func read(_ id: String) async -> (Any?, String?) {
        guard let exchange = exchanges[id] else { return (nil, Self.invalid) }
        do {
            guard let chunk = try await exchange.read() else {
                forget(id, exchange)
                return (NSNull(), nil)
            }
            return (chunk.base64EncodedString(), nil)
        } catch {
            forget(id, exchange)
            return (nil, BrowserNetworkExchange.Failure(error).message)
        }
    }

    private func cancel(_ id: String) -> (Any?, String?) {
        if let exchange = exchanges[id] { forget(id, exchange) }
        return (true, nil)
    }

    // MARK: - Mutators

    /// Ends `exchange` and lets it go, unless a later document reused its id.
    private func forget(_ id: String, _ exchange: BrowserNetworkExchange) {
        exchange.cancel()
        if exchanges[id] === exchange { exchanges[id] = nil }
    }
}
