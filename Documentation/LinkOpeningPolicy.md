# Link opening

The core decides where a followed link or an opened window goes, on both
engines and every platform: the `LinkNavigation` query and the engines'
`LinkActivation` question for a followed link, and `PageOffered` for a window
an engine made. General settings contains one focus preference, **Focus new
tabs opened from links**, which the core keeps in the device store's link
preferences (`LinkBehavior.FocusesNewTabs`); preferences without it use `false`.

| Gesture | Focus off | Focus on |
| --- | --- | --- |
| Command-click or middle-click link | Background tab | Selected tab |
| Same gesture with Shift | Selected tab | Background tab |
| Scripted new window with the same modifier or button gesture | Background tab | Selected tab |
| Direct link or scripted same-page navigation | Current page | Current page |
| Plain click leaving a pinned or saved tab's site, with automatic Peek on | Peek | Peek |
| Unmodified `target=_blank` link, form with a named target, or `window.open` without popup features | Selected tab where links open | Selected tab where links open |
| Form with `target=_blank` | Selected tab where links open on WebKit, after the current tab on Chromium | Selected tab where links open on WebKit, after the current tab on Chromium |
| `window.open` asking for a popup window, on the Mac | Quick Window over the opener's window | Quick Window over the opener's window |
| Any new window from a Quick Window or Peek | Loads in that Quick Window or Peek | Loads in that Quick Window or Peek |
| New window with no address from a Quick Window or Peek | Opens nothing; on WebKit, a file it is then pointed at downloads and a page loads in that Quick Window or Peek | Opens nothing; on WebKit, a file it is then pointed at downloads and a page loads in that Quick Window or Peek |
| Peek's Open In clicked with the new-tab modifier or the middle button, on the Mac | Background tab | Selected tab |
| Explicit window, download, Peek, Quick Window, or Space destination action | Existing action semantics | Existing action semantics |

**Open links at** in the tab settings says where among the open tabs a link's
tab goes, selected or in the background: at the top, at the bottom, or after the
current tab, and where new tabs open until the person chooses. It covers every
link, also one picked from a menu, one its page opens in a tab by itself and one
another app sends. A visit opened from History, a page Crest itself points to,
such as a release's notes or a site's change-password page, and a search for
selected text open as links too. A tab an extension opens by itself and a tab an
agent opens do not follow it (`TabOpening`).

On Chromium the tab a `target=_blank` form opens has no opener, and the engine
finds the page such a tab came from only for a link to an HTTP or HTTPS address.
The core can't tell the form's tab from one an extension opens, so it goes after
the current tab. A `target=_blank` link to any other address, such as a `blob:`
one, goes there too.

The Command/Option preference for Peek still determines which modifier means
"new tab". Shift reverses the focus choice only for a reported new-tab gesture.
The same decision applies on macOS, iPhone and iPad; iPhone and iPad have no
Quick Window, so a popup window opens there as a tab. A script that does not
preserve a link or new-window gesture cannot be classified from the appearance
of its card. Crest does not rewrite sites or infer missing input intent.

A page another page opens stays on its opener's engine, whatever the site's
engine choice. The engine loads the page it made for a new window, so opener
identity, writable blank windows, request bodies and the source profile
survive.

## Loading and residency

Intentionally opened background links start immediately. Selecting the new tab
reuses that page. Memory pressure never unloads a page that has not shown a
document yet, on any platform; afterwards it treats the page like any other tab
page off screen.

Entering a Space is a separate action. An existing unloaded tab remains unloaded
on mere Space entry, and the Mac shows Start Page until explicit tab selection.
Resident and in-flight pages retain their existing behavior.

There is no deferred-loading preference. Public WebKit requires an accepted native
window's view to be returned synchronously, and its opener may immediately write
to or message it. Cancelling that navigation and replaying a URL later would lose
those semantics and can discard request data. A switch that delays ordinary anchors
but still runs scripted windows would give the two paths different loading behavior.
Supporting a broader deferred mode would require a separate, explicit capability
contract before exposing that choice.

## Public API references

- [WKNavigationAction](https://developer.apple.com/documentation/webkit/wknavigationaction)
- [Creating a new WebKit view](https://developer.apple.com/documentation/webkit/wkuidelegate/webview(_:createwebviewwith:for:windowfeatures:))
- [Safari tab settings](https://support.apple.com/guide/safari/tabs-ibrw1045/mac)

The core's link policy tests cover these decisions. Site-specific event
handling and physical keyboard or pointer behavior also need validation in the
running browser.
