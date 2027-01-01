# The DevTools port

Crest opens a port that speaks the Chrome DevTools Protocol, so that an agent
running in a web page, such as SLICC, can drive other tabs. It exists for
iPhone and iPad, where an app has no other way in, and works on the Mac too. It
is on for a fresh install and opens at every launch until the person turns it
off in Settings. Crest remembers that choice across launches, and turning it
back on, as `devTools.isOn` beside `devTools.allowedOrigins` in the app's own
defaults on each device.

## Pieces

| Piece | Owns |
| --- | --- |
| `DevToolsServer`, `DevToolsConnection`, `DevToolsWebSocket` | The loopback listener, HTTP discovery, and WebSocket framing |
| `DevToolsGate` | What may reach the port |
| `DevToolsClient` | One socket's sessions, and the `Browser` and `Target` domains |
| `DevToolsPageSession` | One attachment to a page, which an engine answers |
| `WebKitDevToolsPage`, `WebKitDevToolsDocument`, `WebKitDevToolsRuntime` | The protocol emulated over `WKWebView` |
| `EngineDevToolsPage` | Messages passed through to an engine's own agent, which is Chromium's |
| `DevToolsCertificate`, `DevToolsPin` | The port's certificate, and which pages trust it |
| `MobileBrowserDevTools`, `BrowserMacDevTools` | What each platform exposes, through its own stores |
| `DevToolsLauncherLink`, `DevToolsLauncherSocket` | The Mac's link to Sliccy, the launcher, which serves the browser to programs on the Mac |

Clients use one browser socket and flat sessions: attach with `flatten: true`
and send a top-level `sessionId`. There is no `/devtools/page/<id>` socket.

## Who gets in

The port binds to loopback and answers under an unguessable token, in the path:
`/<token>/json/version` and `/devtools/browser/<token>`. `DevToolsGate` also
checks `Host`, against DNS rebinding, and `Origin`, against web pages. A browser
obeys those two, but any program on the device can forge them, so the token is
what lets a client in. Crest hands it only to the main frame of a page of an
allowed origin, as `crestDevTools`, and raises `crestdevtools` on the page when
it arrives after the page started.

```js
const socket = new WebSocket(crestDevTools.webSocketDebuggerUrl);
```

On the Mac, a page of an allowed origin also goes on running in a tab out of
sight, where WebKit otherwise suspends or slows a page, as the person chose in
Settings. WebKit reads that choice as a page joins the process that loads it. A
page that reaches an allowed origin through a redirect from another origin
therefore keeps the person's choice until it is opened in a new tab.

## TLS

WebKit refuses `http` and `ws` to loopback from an `https` page, even with
App Transport Security's exceptions, and accepts `https` and `wss` once the
page's navigation delegate trusts the server. So a port for `WKWebView` pages
speaks TLS with a self-signed certificate made when the port opens. `DevToolsPin`
accepts exactly that certificate, and only for a page of an allowed origin, so
every other page fails at TLS before it can send anything.

Chromium allows plain `ws` to loopback, so the Mac opens a plain port for
Chromium's pages and tools, and a TLS port for WebKit's pages. If only the TLS
port fails to open, the plain one stays, Settings › Agents says so, and the log's
`DevTools` category names the step that failed and its status.

## What a client can see

A client sees the tabs of unlocked Spaces, which on iPhone and iPad means the
Spaces windows show. It never sees a private window, a locked Space, the Space
of an account an organization manages, or a page of an allowed origin, which are
the clients' own: those pages hold what an agent must not read, so they can't be
attached to or navigated to, and their cookies aren't reported. A page a client
touched can't navigate into such an origin, which its navigation delegate
refuses. A page of an allowed origin in a managed Space is offered neither the
port nor any bridge below.

## WebKit's limits

`WKWebView` exposes no protocol to an app, so these differ from Chromium:

- **Input is DOM events**, which a page can tell from the person's own. WebKit
  makes no trusted input for an app. A client that checks `isTrusted` and
  dispatches its own events, as Slicc's does, has `Input` acknowledged and
  dropped, so one click isn't delivered twice. Slicc identifies itself with
  `Slicc.action`.
- **Only the main frame** can be driven. `Page.getFrameTree` and `DOM.getDocument`
  still list a page's frames, so a client can tell what it embeds. They come from
  the DOM, open shadow roots included, and from the document's resource timeline
  and the navigation delegate, which is all a closed shadow root gives up. The
  delegate alone sees a frame nested in a cross-origin frame, and only from when
  the port opened, so a page already loaded by then can hide one until it reloads.
  `Page.createIsolatedWorld` refuses a child frame.
- **Only documents can be paused.** `WKWebView` can't pause a request, but a
  navigation delegate can hold a navigation, so `Fetch.enable` with `Document`
  patterns raises real `Fetch.requestPaused` events and answers
  `continueRequest` and `failRequest`. A document that's held never loads, and a
  client that doesn't answer is refused. The answer carries
  `holdsDocuments: true`. Anything wider fails with `error.data` of
  `documents-only`, so a client can tell this from other failures. A popup a
  page opens runs in a page of its own, which a hold doesn't cover: `WKWebView`
  needs the new view at once, so the popup can't wait for an answer. It loads with
  the person's cookies, and a client can't reach a protected one. This is accepted.
- **Network events are reports** of finished resources, with no headers or
  bodies, from `PerformanceObserver`.
- **Dialogs** go to a client that enabled `Page`, as `Page.javascriptDialogOpening`
  with the `frameId` that asked, and are dismissed if it doesn't answer within 10
  seconds. A child frame the port has no id for goes unnamed. Without such a client
  the person answers them, in Crest's own UI. A leave-page question stays with the
  person. A client only hears of it, with `type: beforeunload` and
  `hasBrowserHandler: true`, and `Page.handleJavaScriptDialog` fails with
  `error.data` of `person-answers` until the person has answered. That value is
  Crest's own, not the protocol's: Chromium sets `hasBrowserHandler` for every
  dialog in a window, so a client can't tell from that alone.
- **A load the person holds up** isn't reported as done. If they stay,
  `Page.navigate` answers `errorText: net::ERR_ABORTED`, as Chromium does, and
  `Page.reload` and `Page.navigateToHistoryEntry`, whose replies have no such
  field, fail. If they haven't answered after 10 seconds, all three fail with
  `person-answers`, and the page may still load later. Clients stop listening
  after 15 or 30 seconds, so a later answer would reach none.
- **`Target.setAutoAttach`** answers *not found* on a page session, deliberately.
  `WKWebView` has no frame targets to attach to, and a client's guard reads that
  answer to fail closed on a page with iframes. Don't answer it as a no-op: that
  promises child sessions that never come, and lifts the guard's lock.
- **A new document's scripts** run once it commits, so a page's first inline
  scripts may run first.

## What `holdsDocuments` promises

`Fetch.enable` answers `holdsDocuments: true`, and clients take that on Crest's word
because they can't check it. Slicc's node and seven's guard both rely on these, and
slicc-cli's README keeps the same list, so a change that breaks one must stop sending
the field:

- Each matching document, in any frame, waits for the client's answer, and one that
  gets no answer doesn't load. That includes a child frame restored from history:
  WebKit asks the navigation delegate for it, as measured on a page evicted from the
  back-forward cache. A page restored from that cache loads nothing, so it brings back
  only what was already let through.
- The hold on a client's own session stays in place whatever other sessions do,
  including their interception, bypass and observation. `Network.setBypassServiceWorker`
  changes nothing here, and `Fetch` and `Network` have no browser-level commands.
- `Input` stays in the main document and never reaches a child frame. Of the
  editing commands a key can carry, it runs `selectAll`, `undo` and `redo`.
- `Page.getFrameTree` and `DOM.getDocument` list child frames by address, and never
  return a child frame's content.
- That frame evidence gives every frame its `url` and `securityOrigin`, within the
  limits below. Addresses a frame left stay listed until the page's next document, so
  the list can only say too much.
- `Runtime.callFunctionOn`, `Runtime.getProperties`, `Accessibility` and the other
  allowed `DOM` commands, on any object including one for a frame's window, stay in
  the main document and never cross into a child frame.
- `Runtime.evaluate` keeps the page's same-origin rules, and so does every world
  `Page.createIsolatedWorld` makes. `grantUniveralAccess` is ignored.
- Cookie answers report a cookie's real `domain`. `Network.getCookies` defaults to the
  page and its frames and follows the rules of a request: host-only and domain cookies,
  paths on their separators, and secure cookies only to secure addresses. A cookie
  write goes where it says, never to the active tab, and fails when its `url` and
  `domain` disagree. `Network.deleteCookies` needs a `url` or `domain`.
- Target and history evidence is truthful, and `Target.createTarget` makes a new tab
  at the given address.

### Where the promises stop

Clients should know these, because Crest can't remove them:

- **Cookie partitions.** Neither `HTTPCookie` nor `WKHTTPCookieStore` says whether a
  cookie is partitioned, so answers have no `partitionKey`, and a missing key doesn't
  prove there's no partition. A write with `partitionKey` fails.
- **Frames from before the port.** A frame nested inside a cross-origin frame is known
  only from the navigation delegate, which records it while the port is open. One
  loaded before that isn't listed. Frames that a page can see for itself are.
- **A child frame's origin.** `securityOrigin` comes from the frame's `url`, not from its
  document, which no API reports. A blank or `srcdoc` frame takes the page's origin,
  or `null` when the page can't reach its document, as under a sandbox or after it
  was sent somewhere else. A frame loaded before the port opened shows the
  address it asked for, even if a redirect took it elsewhere. While the port is open,
  the redirect's address is listed too, because the navigation delegate sees each hop.
- **Frames that failed.** `unreachableUrl` is never sent. WebKit doesn't report a child
  frame's failure, so `url` stays the address the frame asked for, which hides nothing.
- **Bodies and correlation.** `Network.getResponseBody` is refused, because `WKWebView`
  doesn't expose bodies. `Fetch.requestPaused`'s `networkId` matches no `Network` event,
  since those come from the page's own timeline and have ids of their own.

Child frames have ids that stand for an address, since `WKWebView` names no frame.
Two frames at one address share an id on `Fetch.requestPaused` and `Page.frameNavigated`.
`Page.frameAttached` and `Page.frameNavigated` come when a child frame is let through,
since no delegate call follows its commit, so one that then fails was still reported.

## The link to Sliccy

On the Mac, Sliccy Browser serves the same browser to Sliccy, its launcher
(`ai.sliccy.mac`), which serves the DevTools protocol to programs on the Mac,
such as `playwright-cli`, and decides which of them get in. The browser opens
no port for it: Sliccy listens on a Unix domain socket in the app group the two
apps share, `S8LB56P782.ai.sliccy`, at `cdp.sock` in the group's container, and
`DevToolsLauncherLink` dials it. Only a build entitled to that group offers the
link, so Crest's own builds never do. It is on until the person turns it off
under Settings › Agents, which Crest remembers as `devTools.launcherLink`, and
it is apart from the port: either can be on without the other.

The browser talks only to a launcher macOS vouches for. Before it writes
anything, `DevToolsLauncherSocket` reads the listening program's audit token
from the connection and checks that it runs as this user and meets
`anchor apple generic and certificate leaf[subject.OU] = "S8LB56P782" and identifier "ai.sliccy.mac"`.
Sliccy checks the browser the same way, against `ai.sliccy.browser`. While
nothing answers, the browser tries again, waiting from one second up to 30;
Sliccy posts the distributed notification
`ai.sliccy.mac.devtools-link.listening` when it starts listening, and the
browser dials at once. Sliccy hangs up without a word on a browser it won't talk
to, so a connection counts only once it lasted two seconds or carried a line.
After one that ended sooner, the browser waits 30 seconds.

Each side sends one JSON object per line, at most twice the port's 64 MiB
message limit plus 64 KiB long, as Swift encodes an enum with associated
values:

| From | Line | Means |
| --- | --- | --- |
| Browser | `{"hello":{"version":1,"product":"Crest (WebKit)","userAgent":"Mozilla/5.0 (Macintosh; …","protocolVersion":"1.3"}}` | Its first line: the link's revision and what `/json/version` names, which starts with the app's own name, and the user agent WebKit's pages send. A launcher that doesn't speak the revision hangs up |
| Sliccy | `{"open":{"channel":7}}` | A client connected; Sliccy numbers it |
| Sliccy | `{"message":{"channel":7,"text":"{\"id\":1,\"method\":\"Target.getTargets\"}"}}` | One DevTools message from the client, as text |
| Browser | `{"message":{"channel":7,"text":"…"}}` | One reply or event for the client |
| Sliccy | `{"close":{"channel":7}}` | The client went |
| Browser | `{"closed":{"channel":7}}` | The browser ended the channel, or refused it: it takes 32 at once |

A channel is a client of the browser socket, as `/devtools/browser/<token>`
is: it attaches with flat sessions and sees what the port's clients see, the
tabs of unlocked Spaces without a private window or a page of an allowed
origin. Sliccy answers `/json/version` and `/json/list` itself, from the hello
and from `Target.getTargets`. A line that doesn't decode ends the link, and
its end, or turning the link off, ends every channel's sessions.

## iOS lifetime

iOS suspends a web view no window holds, so while the port is on,
`MobileBrowserDevTools` keeps the pages involved in a window, behind the browser.
It can't keep Crest itself running: the port stops when Crest leaves the
foreground, and reopens with a new token when it returns. A client that was
connected must connect again.

## Vault store

SLICC's vault runs in a frame inside SEVEN and keeps its records in IndexedDB.
WebKit holds a cross-origin frame's storage in memory, so those records are gone
when Crest quits, and the person enters their keys again. This is separate from
the port, and works with the port off.

`BrowserVaultStore` keeps each Space's entries for an origin in a file sealed
with AES-GCM, excluded from backup, with a key per Space in the device-only
Keychain. The sealed data is bound to its Space and origin, so a file can't be
moved to stand in for another.

`BrowserVaultKey` keeps a second key for each Space and vault origin, the one the
vault seals its values with: 256 random bits that Crest makes, in a
generic-password Keychain item readable only while the device is unlocked, never
synchronized and never exported. No call answers it; a vault learns only its id,
and asks Crest to seal and open. What Crest seals is bound to its Space and
origin as well as to the vault's own additional data, so a ciphertext from one
origin or Space never opens in another. Deleting a Space deletes its files and
both kinds of key.

A page reaches it through `webkit.messageHandlers.crestVaultStore.postMessage`,
which answers with a promise. Bytes cross as base64:

| Call | Answer |
| --- | --- |
| `{op: "get", key}` | The string, or null |
| `{op: "put", key, value}` | true |
| `{op: "delete", key}` | true |
| `{op: "list"}` | The keys, sorted |
| `{op: "update", entries}` | true, once every entry with a string is put and every one with null deleted, all in one write |
| `{op: "keyEnsure"}` | The id of the origin's key, made now if there is none |
| `{op: "seal", value, ad}` | `value` sealed with AES-GCM and a fresh nonce under the origin's key, bound to `ad`: nonce, ciphertext and tag |
| `{op: "open", value, ad}` | What `seal` sealed with the same `ad`, in the same Space and origin |

Failures reject with `EACCES`, `EINVAL` or `EIO`. An origin keeps at most 16 MiB
in a Space, and `EIO` is also what a call over that limit gets. One seal or open
takes at most 1 MiB and answers `E2BIG` above it; a ciphertext that doesn't open
answers `EINVAL`. Calls run off the main actor, a page's calls in the order it
posts them. Deleting a Space erases the store of each profile the deletion
erases, never of one its successor keeps: it waits for the calls those profiles
posted and refuses new ones with `EACCES` until the deletion is done.

Two lists decide who gets through. `devTools.allowedOrigins` names the pages that
are offered the handler at all, so an ordinary site doesn't see it.
`devTools.vaultOrigins`, `https://vault.sliccy.ai` by default, names the frames it
answers, judged by the origin WebKit reports for the sender. SEVEN's own page is
refused: an agent runs there, and the vault exists to keep values from it. A
window a page opens shares that page's handler, and one more caller gets
through: the main frame of a vault origin's own window, such as the vault's lock
popup, when a page of an allowed origin in the same Space opened it. Crest
remembers who opened each window when it creates it. A vault page the person
opened any other way gets nothing.

Private windows and ephemeral sessions get no handler, since their storage is
meant to end with them. This is iOS only: SEVEN on a Mac has Chrome.

## Network bridge

slicc-extension gives SEVEN the whole web in Chrome: its rules add permissive
CORS headers to what SEVEN's page fetches, and `sliccExtension.fetch` fetches
from the extension itself. `WKWebView` can't change a response's headers, so
Crest answers a fetch itself instead. While **Let allowed websites reach any
site** is on, which it is until the person turns it off, and Crest remembers as
`devTools.reachesAnySite`, the main frame of a page of an allowed origin gets
`crestNetwork.fetch(url, init)`, and hears `crestnetwork` when it arrives after
the page started. This is separate from the port, and works with the port off.

`BrowserNetworkSession` sends each request with an ephemeral `URLSession` that
keeps no cookies, credentials or cache, so a request carries nothing of the
person's, whichever Space asked. The answer is a `Response` whose body streams:
the page reads it in pieces of at most 1 MiB, and the transfer pauses while
more than 4 MiB wait unread. Like slicc-extension's:

| `redirect` | Result |
| --- | --- |
| `follow` (default) | Follows redirects; sets `response.url` and `response.redirected` |
| `error` | Rejects on any redirect |
| `manual` | One hop: the real 3xx status and headers |

Headers a page can't send, such as `Cookie`, `Origin`, `Referer` and
`User-Agent`, go only to the origin the page addressed: a redirect to another
origin drops them, and `Authorization` too. `Set-Cookie` never reaches the page.

The page reaches `BrowserNetworkBridge` through
`webkit.messageHandlers.crestNetwork`, which Crest adds only for a document of
an allowed origin, in a page of the person's own that isn't private and whose
Space is unlocked, and takes away when another document commits. Every call is
judged again by the origin WebKit reports for the sending frame, which must be
the page's own main frame, and is refused once the option is off. A new
document ends the requests the last one left open.

This covers WebKit's pages, on iPhone, iPad and the Mac. On iOS, App Transport
Security still keeps plain `http` to other hosts out of reach.

## Folder bridge

In Chrome, SEVEN mounts a local folder with `showDirectoryPicker()`. WebKit has
no folder picker, and it can't hand a folder's handle to the kernel's worker.
So Crest picks the folder itself and serves it with slicc-kernel's `hostfs`
protocol, which the kernel reaches over a `MessagePort`. The main frame of a
page of an allowed origin, in a page of the person's own that isn't private and
whose Space is unlocked, gets `crestFolders`, and hears `crestfolders` when it
arrives after the page started:

| Call | Answer |
| --- | --- |
| `pick()` | Shows the Files picker on iOS, or an open panel on the Mac, and answers `{source, name}` for the folder picked, or null. `source` always starts with `crest:` |
| `connect(source, {readonly})` | A `HostfsTransport` over the folder, for `serveHostfsPort` |
| `forget(source)` | Drops the grant; the folder itself is untouched |

`connect` rejects with `ENOENT` when no grant of the page's names the source,
and `EACCES` when the page may not use folders at all; both are for good, and
the page drops the mount. While the page can't use folders for now, as while
its Space is locked, calls fail with `ENOTCONN`, and a folder that can't be
opened, as while its volume is away, with `EIO`; the kernel tries those again.

`BrowserFolderGrants` keeps each folder as the platform's bookmark, under a
`crest:<id>` source, for the Space's profile and the origin it was picked for.
No other origin or Space reaches it, and deleting a Space drops its grants. A
source stays valid across reloads and relaunches, so a page mounts its folders
again without asking.

A transport's calls are the hostfs operations, as slicc-node answers them
(`stat`, `list`, `mkdir`, `rmdir`, `unlink`, `rename`, `symlink`, `readlink`,
`setattr`, `statfs`, `open`, `read`, `write` and `release`), and fail with
the same errno names as `code`. Paths are relative to the folder, and a path
that climbs out is `EACCES`. Crest opens a path one folder at a time from a
descriptor of the picked folder and never follows a link, so a link on the way
is `ELOOP`, and nothing a page swaps in meanwhile leads outside. The kernel
follows links itself. A mode outside `0o7777`, or a time more than about 285
years from 1970, is `EINVAL`. Reads and writes move at most 1 MiB, as base64. A
read-only transport refuses every change with `EROFS`.

Every folder's attr carries a `directoryKey`: the connection's own scope, then
the folder's device, inode and birth time, so a folder made in place of a
deleted one gets a new key. The transport grants `checkedMkdir`: a `mkdir` that
names a `parent` key checks it on the descriptor the walk opened and makes the
folder on that same descriptor. A parent that moved, was replaced or became a
link answers `ESTALE`, and nothing is made. It grants `checkedCreate` the same
way: an exclusive `open` with `create` and a `parent` key is checked on the
walk's descriptor and made there with `openat`, an existing name is `EEXIST`
and stays as it was, and a `parent` on any other `open` is `EINVAL`. This is
what lets the kernel's root create folders and files below a mount another
user owns.

The watch reports the changes the page makes and those other apps make through
file coordination. A page can only be answered, not sent something, so it asks
for the next batch of changes and gets a ping after 15 s without one. A
connection closes when its watch ends, and a new document closes every
connection the last one opened, with the files they held open.

This covers WebKit's pages, on iPhone, iPad and the Mac.

## Chromium

Pass-through needs a client inside the engine, `PageDevTools` in the overlay. It
reaches one page's agent host, as an untrusted client, and `EngineDevToolsPage`
refuses what would reach past that page. It is an engine input, so it ships only
with a new published engine.
