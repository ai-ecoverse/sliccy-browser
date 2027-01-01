# Sliccy Browser

Sliccy Browser is ai-ecoverse's iPhone, iPad, Apple Vision Pro and Mac build of
this fork. It runs the fork's code under its own name, icon, bundle identifier, signing team and
iCloud container, as [TRADEMARKS.md](../../TRADEMARKS.md) asks of a modified
build. It is based on Crest, and is not affiliated with or endorsed by Crest
or Paul Davis.

Upstream's files stay as they are: `brand.py` copies the iOS app's and share
extension's `Info.plist` and entitlements into `.generated/` with the fork's
values, and `Sliccy.xcconfig`, passed to `xcodebuild` with `-xcconfig`, points
the build at those copies, the fork's brand and its signing. `SliccyMac.xcconfig`
does the same for the Mac app. `project.yml` adds the brand to both app targets
and a build phase to the apps and the share extension, and a few upstream views
leave something out under the `SLICCY` condition.

| | Crest | Sliccy Browser |
| --- | --- | --- |
| Name | Crest | Sliccy Browser, labeled Sliccy on the Home Screen and in the share sheet |
| Bundle identifier | `com.pauldavis.crest` | `ai.sliccy.browser` (share extension `ai.sliccy.browser.share`) |
| Team | Paul Davis | `S8LB56P782` |
| iCloud container | `iCloud.com.pauldavis.crest` | `iCloud.ai.sliccy.browser` |
| Icon | Crest's, with alternates | `SliccyIcon`, no alternates, with a visionOS layered icon |
| Mark | Crest's paper banners | SLICC's cone, on an ink tile |
| Colors | Crest's cream, ink and blue | The SLICC website's near-blacks, off-white and red |
| Setup's steps | Sky, coral, sage and butter | Mint, strawberry, blueberry and mango |
| Display face | Allo | Space Grotesk |

## The brand

The brand comes from SLICC's website (`ai-ecoverse/slicc-website`): its dark
grounds, `#E0244F` for actions, its code green and highlight orange, Space
Grotesk, and the cone from SLICC's logos.

- `Sliccy.xcassets` holds the app icon, `SliccyPreview` (the icon as
  Settings and the Start Page draw it), `SliccyMark` (the cone) and
  `SliccyAccent`, the app's tint.
- `Resources/` holds Space Grotesk, under the SIL Open Font License.
- `Sources/` holds stand-ins for upstream files: the palette, the theme,
  the display face, the mark, the app icon, the app icon picker, which the
  build hides since there are no alternate icons, and the product identity,
  which names the app Sliccy Browser in About but keeps Crest's names for its
  keychain entries and, outside the Mac app, its folders, and setup's page on
  bringing tabs in from a Mac. Those in `Sources/Mac/` are the Mac app's alone.
  Each keeps its upstream type's name and members, so the rest of the app reads
  it unchanged.
  They compile only under the `SLICCY` condition `Sliccy.xcconfig` sets,
  and the xcconfig leaves the upstream files out with
  `EXCLUDED_SOURCE_FILE_NAMES`. `brand.py` records the hash of each upstream
  file and stops the build when upstream changes one: bring the change into
  its stand-in, then update the hash.
- The app's name in its strings: `brand.py strings`, a build phase that runs
  only when `SLICCY_BRAND` is `YES`, rewrites the built string tables of the
  app and the share extension, naming the app Sliccy Browser wherever a string
  of the catalog, or one the compiler found in the sources, names Crest.
  Strings where Crest is a Space's emblem or tincture, the browser-data file
  format, or upstream's own website and releases keep the word (`KEPT_KEYS`).

## The Mac app

Sliccy Browser for Mac is the `Crest` scheme, built with `SliccyMac.xcconfig`.
It runs every page in the system's WebKit. It leaves out what Crest for Mac has
and an app from the App Store can't or needn't have:

- Sparkle, its feed settings and Check for Updates: the App Store and TestFlight
  update the app. `Sources/Mac/` holds the updater's stand-ins.
- The agent helper `crest-browser` and Stop All Agents: Sliccy, the launcher,
  reaches the browser through the link
  [DevToolsPort.md](../../Documentation/Architecture/DevToolsPort.md) describes.
- The Engines page in Settings, as there is one engine.
- The Dock tile plug-in, which draws Crest's alternate icons.
- Crest's Picture in Picture window, which takes the private `PIP.framework`.
  WebKit shows its video in the system's window instead.
- Passkeys for websites. A Mac browser needs Apple's
  `com.apple.developer.web-browser.public-key-credential` entitlement for them,
  which the team doesn't have.

The app runs in the App Store's sandbox. `MAC_SANDBOX` in `brand.py` lists what
it may do there. So it can't look through other apps' data for browsers setup
doesn't list. It reads a listed browser's folder once the person allows it in
the panel setup opens.

One entry is an exception from the sandbox. WebKit asks the system service
`com.apple.Safari.SafeBrowsing.Service` whether a page is fraudulent. The
sandbox refuses it to any app but one that loads the private
`SafariSafeBrowsing.framework` at launch, and WebKit then opens the page without
a warning. Apple wants the reason for each exception and decides in App Review
whether an app may have it. `build-mac.sh` uploads no app with another one, or
without this one.

It keeps its data in folders of its own name, so it can be installed beside
Crest, and a copy built under another identifier keeps folders of that name.
The iPad app has the same bundle identifier, so on a Mac both may use one
container. `ProductContainer` gives the Mac app names of its own there for
settings, files and website data, and it leaves the iPad app's alone. It doesn't
take them over: Spaces, tabs and other synced data come through iCloud, but
website logins, settings of the device and the values of SLICC's vault don't.
The Mac app has no older version, so it also skips what Crest does on a first
launch: taking over the session and settings an older version left.

Passwords have the names and the keychain access group they have on iPhone and
iPad, so iCloud Keychain carries them between the apps, and on one Mac both apps
see the same ones. The keys of SLICC's vault and the DevTools port's certificate
never leave the device, and the Mac app names its own apart
(`ProductContainer`), so neither app can delete the other's.

Deleting a Space deletes its passwords and saved cards. With iCloud sync on, the
Space goes from the other app too. If sync has been turned off in either app
since both got the Space, the other app on the same Mac keeps the Space but
loses its passwords and cards. Passwords in iCloud Keychain go from every
device, as they do between an iPhone and an iPad. Spaces the two apps never
synced are unrelated, whatever their names.

The app still calls these private WebKit and AppKit methods, each only where
the running system has it:

| For | Methods |
| --- | --- |
| Web Inspector | `_inspector`, `_setDeveloperExtrasEnabled:` |
| Feature flags | `_features`, `_isEnabledForFeature:`, `_setEnabled:forFeature:` |
| Closing a page | `_close`, `_tryClose` |
| Page zoom | `_viewScale`, `_setViewScale:` |
| Visited links | `_visitedLinkStore` |
| Picture in Picture | `_setAllowsPictureInPictureMediaPlayback:` |
| Popup windows | `_wantsPopup` |
| Swiping back | `_pageRefForTransitionToWKWebView`, `WKPageRubberBandsAtLeft` and `WKPageRubberBandsAtRight` with their setters |
| Double-clicking the title bar | `_zoomFill:` |

Its pages' delegate also answers five private WebKit callbacks: saving a
document's data, video entering or leaving Picture in Picture, leaving a page
with unsaved changes, unused scrolling and leaving full screen.

## Where the app opens

SLICC runs in a tab and should come back with the app. So on iPhone, iPad and
Apple Vision Pro each window opens on the tab it was on, where Crest opens on
the Start Page, unless Start on new tab is on. On the Mac only a new install
starts that way, and When Crest opens in Settings changes it.

## Session cookies

Many sites sign people in with a cookie that has no date, which WebKit forgets
when the app quits. Sliccy Browser keeps these session cookies on every
platform, so its tabs come back signed in after a quit, an update or a crash.
`Sources/SessionCookies/` holds the code, behind `WebKitSessionCookieKeeping`.

- **What is written.** One file for each profile, in `SessionCookies` beside the
  session file, in the app's own container and out of its backups. It holds the
  profile's session cookies with all their attributes, sealed with AES-GCM and
  bound to the profile. The profile's key is a Keychain item that never leaves
  the device and can be read from its first unlock on. A cookie with a property
  that couldn't be brought back isn't kept. Private profiles live in memory, and
  nothing of theirs is written.
- **When.** WebKit tells of each change to a store's cookies. A cookie the site
  replaced or deleted leaves the file at once, a new one is in it within a
  second. Quitting and going to the background read the store once more and wait
  for the save. The file is replaced in one step, and deleted if that fails. WebKit
  tells of a change a few milliseconds after it made it, so a crash in between
  can bring back a cookie the site just deleted.
- **At launch.** A profile's pages wait for its cookies, for five seconds at
  most. After that they open without them, the file is deleted, and the log's
  `SessionCookies` category says so. A cookie WebKit takes only then is taken
  back again, for the site's newer one if there is one. A cookie the store already has is never
  replaced. While the device hasn't been unlocked since it started, the file
  stays and the pages wait.
- **When it goes.** Clearing website data, for one site or all, deletes the file
  first, and what is left in the store is saved again. Clearing only the history
  or the cache leaves it alone. Erasing a profile deletes its file and key. So
  does a launch at which none of the profile's Spaces has a tab.

## Files WebKit leaves behind

WebKit keeps a temporary copy of each file a page writes with `createWritable()`,
even once the stream is closed, and SLICC writes thousands a day. On iPhone, iPad
and Apple Vision Pro they lie in the app's own temporary folder.
`Sources/SliccyWritableStreamLeftovers.swift` lists those of earlier launches
before the app uses WebKit, and deletes them in the background 30 seconds later.
A file made since then is never touched. The log's `WritableStreamLeftovers`
category says how many went and their size. The Mac app's sandbox can't reach
WebKit's folder, so it deletes none.

It is [WebKit bug 337393](https://bugs.webkit.org/show_bug.cgi?id=337393). Once
every iOS and visionOS the app supports has the fix, remove the file, its test
and its call in `CrestMobileApp.swift`.

## Sharing tabs

Sliccy, ai-ecoverse's Mac app for SLICC
(`ai-ecoverse/sliccy-app`, `ai.sliccy.mac`), joins this app's iCloud container
and shares tabs with it through a zone of their own, `SliccyTabs`. That zone sits
beside `CrestPrivate`, where Crest syncs Spaces. Crest's sync engine reads only
its own zone, and the tab sharing reads and writes only `SliccyTabs`.
Sliccy's `docs/TAB-SYNC.md` describes the records both apps read and write.

- Tab sharing follows Crest's iCloud sync (`SliccySharingAuthorization`).
  While Settings' "Sync with iCloud" is off, nothing is fetched, published or
  sent, and this device's record is deleted. While sync is on but can't run
  with the current account (the account is changing or unavailable, or the
  person hasn't chosen which copy to keep), nothing is read or written at all,
  and other devices' tabs stop showing. A sync checks this again after every
  call to iCloud and stops there when it changed; a sync asked for meanwhile
  runs once it ends. An account change drops everything known of the zone,
  including which tabs sent here already opened, and a fetch that started
  under the old account keeps nothing it read. A pause within the account keeps
  that memory, so a tab that opened never opens again.
- Each device publishes one `SliccyDevice` record with its tabs. Sliccy lists the
  tabs of its live SLICC instances, one group each. This app lists the web tabs of
  every Space that isn't locked, one group each, with the addresses Super Copy
  cleans.
- A record's `platform` is `ios`, `visionos`, `mac-browser` for Sliccy Browser
  on a Mac, or `mac` for Sliccy. The Mac app keeps a device ID of its own in its
  own settings, never in the app group it shares with Sliccy, or the two would
  overwrite each other's record. It publishes the Mac's exact computer name, as
  Sliccy does, since the name alone says that two records are of one Mac.
- The Start Page offers the tabs of SLICC instances once a Mac shares some. A tab
  opens in the Space shown, and Open All opens an instance's tabs at once.
- A tab's menu sends it to a Mac as a `SliccyTabRequest`. On a Mac with both apps
  the Mac's name means Sliccy Browser, which opens any web tab, and Sliccy comes
  below it as "SLICC on" that Mac (`SliccyTabReceiver`). A Mac with Sliccy alone
  has just its name. Two Macs of one name both stay in the menu. Tabs sent here
  open behind the tab shown in the window in front: in the Space the sender named,
  else the one shown, else the first, whichever isn't locked. A private window
  and a temporary one on the Mac never take them; with no other window open they
  join the app's own Spaces and show once a window does. A request is
  deleted only once its tab opened; until then every sync tries again.
- `Sources/TabSharing` holds the sharing, under the `SLICCY` condition. It
  fetches when the app comes to the front and every 30 seconds while it is there,
  and on the Mac every five minutes behind other apps, without a second sync
  engine beside Crest's. A page of changes that failed is
  read again, since its token isn't kept. Six upstream files call into it,
  each under `#if SLICCY`: the app's launch and phase changes
  (`CrestMobileApp.swift`, `BrowserMacShell.swift`), the window in front
  (`MobileBrowserWindowScene.swift`, `BrowserMacWindowScene.swift`),
  the Start Page (`BrowserStartPageStack.swift`) and a tab's menu
  (`BrowserSidebarMenu.swift`). The core answers that menu's rows, and
  `SliccyTabMenuRows` puts Send to Mac after the one that copies the link.
- `CrestMobileTests/SliccyTabSharingTests.swift` tests it, also under
  `SLICCY`. Run it on the Simulator with the xcconfig, which gives only the app
  and its share extension the generated Info.plist and entitlements:
  `xcodebuild -project Crest.xcodeproj -scheme CrestMobile -xcconfig Fork/Sliccy/Sliccy.xcconfig -destination 'platform=iOS Simulator,name=<device>' CODE_SIGNING_ALLOWED=NO -only-testing:CrestMobileTests/SliccyTabSharingTests test`.
  Fork CI runs it on every pull request.
- Setup's page on bringing tabs in stands in for upstream's, which names Crest on
  the Mac, and names Sliccy on the Mac instead.

## Building

Crest.xcodeproj is generated, as upstream's, so run `mise run bootstrap`
once per clone, and again after `project.yml` changes.

```sh
Fork/Sliccy/build-ios.sh device <udid>   # build and install on a device
ASC_KEY_ID=… ASC_ISSUER_ID=… Fork/Sliccy/build-ios.sh testflight
ASC_KEY_ID=… ASC_ISSUER_ID=… Fork/Sliccy/build-ios.sh testflight visionos
```

For the Simulator, write the generated files, then build with the xcconfig
and without signing:

```sh
python3 Fork/Sliccy/brand.py
xcodebuild -project Crest.xcodeproj -scheme CrestMobile -xcconfig Fork/Sliccy/Sliccy.xcconfig \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

`testflight` archives, exports with `ExportOptions.plist`, checks the
package's identity, build number and entitlements, and uploads it with
`altool`, authenticated by the App Store Connect API key `ASC_KEY_ID` in
`ASC_KEY_PATH`, by default
`~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8`. `BUILD_NUMBER` sets
the build number; by default it's the UTC time, so each upload is newer than
the last. Set `SLICCY_WEB_BROWSER=1` once Apple has granted the team the
Default Web Browser entitlement for `ai.sliccy.browser`: without it WKWebView
gives pages no service workers, which SLICC needs.

The Mac app builds the same way, with its own xcconfig. Give a copy for testing
another bundle identifier, whose settings and data folder are then its own, and
launch it with `CREST_ISOLATED_SESSION=1`, so it never opens the data of an
installed one:

```sh
python3 Fork/Sliccy/brand.py
xcodebuild -project Crest.xcodeproj -scheme Crest -xcconfig Fork/Sliccy/SliccyMac.xcconfig \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO \
  SLICCY_BUNDLE_IDENTIFIER=ai.sliccy.browser.test build
```

`build-mac.sh` makes the Mac app for TestFlight. It archives it with the Mac App
Store profile, checks its identity, build number, sandbox with its one
exception, and signature, puts it in an installer package signed with the team's
Mac installer identity, and uploads that with the key `build-ios.sh` takes.
`package` stops before the upload. `MAC_INSTALLER_KEYCHAIN` names the unlocked
keychain that has the installer identity, when it isn't one in use. Don't open
or install the app it makes on a Mac with Sliccy Browser: it has the installed
app's identity and would open its data.

```sh
ASC_KEY_ID=… ASC_ISSUER_ID=… Fork/Sliccy/build-mac.sh testflight
Fork/Sliccy/build-mac.sh package <folder> ARCHS=arm64
```

A crash report from the Mac app holds only addresses, and its package takes no
debug symbols to App Store Connect. `build-mac.sh` leaves them in
`SYMBOLS_FOLDER`, and each TestFlight run on GitHub keeps them for 90 days as
`Debug-Symbols-macOS-<build number>`. With the report's architecture, the load
address of the app or of `CrestCore.Native.dylib` and the frames' addresses,
`atos` names the functions. The core's symbols are in `osx-arm64` and `osx-x64`.

```sh
gh run download <run> --repo ai-ecoverse/sliccy-browser --name Debug-Symbols-macOS-<build number> --dir symbols
atos -o "symbols/Sliccy Browser.app.dSYM/Contents/Resources/DWARF/Sliccy Browser" -arch arm64 -l <load address> <address> …
```

## Checks on pull requests

`.github/workflows/fork-ci.yml` builds the iOS and Mac apps only as Sliccy
Browser, in Release and unsigned, and runs `CrestMobileTests` on one iPhone
simulator and `CrestTests` in the Mac app, without the tests the workflow skips
by name. So a change that
breaks this build, or an upstream change to a file `Sources/` stands in for,
fails the pull request rather than the TestFlight build after it. Crest's own
iOS build isn't compiled there; its Mac sources are, as part of the Chromium
host. The tests of Crest's updater don't run, since the Mac app has none. The
tests' fixtures are left out of a Release
build unless it passes `SLICCY_TEST_CONDITIONS=CREST_TEST_FIXTURES`, which only
that workflow does.

## TestFlight from main

Every push to `main` runs `.github/workflows/fork-testflight.yml` for iPhone
and iPad, and `fork-testflight-visionos.yml` and `fork-testflight-macos.yml`
beside it, which call it for Apple Vision Pro and the Mac. Each can also be
started by hand on `main`. Each platform's runs queue, so each push gets its own
build and no two uploads of a platform overlap, and no platform waits for
another or fails with it.

1. On GitHub's Xcode 27 runner, `.github/fork/signing.sh` imports the Apple
   Distribution identity into a keychain of its own and installs the two App
   Store profiles, after checking each is the App Store profile of its
   bundle. For the Mac it installs the Mac App Store profile and the Mac
   installer identity as well, and `build-mac.sh testflight` builds, checks and
   uploads. For the others `build-ios.sh testflight <platform>` does with
   `SLICCY_WEB_BROWSER=1`, numbered with the UTC time, or one more than the
   newest build in App Store Connect when that is higher. The keychain,
   profiles and key are deleted afterwards.
2. On Linux, `.github/fork/testflight.py distribute` waits until App Store
   Connect has processed the build, sets What to Test to the iPhone and iPad
   release notes added since the platform's last successful run (or the
   merged pull request's title when there are none), adds the build to the
   internal group Internal and then the external group Public, and submits it
   for Beta App Review. Internal is for people with an App Store Connect
   account on the team, who get the build at once; Public's testers get it when
   Apple approves it. The Vision Pro app is the iPhone and iPad app built for
   visionOS, so both get the same notes; a note about Vision Pro alone says so.
   The Mac build gets the notes that reach the Mac, without those `MAC_LEFT_OUT`
   names in `testflight.py`, on what the Mac app leaves out. Merging an upstream
   release adds its own to that list.
   Apple reviews one build of a platform's version at a time: while another
   waits for review, the build stays in Public as Ready to Submit and the run
   still succeeds. Submit it in App Store Connect once that review ends.

To keep a platform's builds from Public and from Beta App Review for a while,
list it in the repository variable `TESTFLIGHT_INTERNAL_ONLY`: `ios`,
`visionos` or `macos`, several separated by commas. Its builds then go to Internal and stop
there, and the run succeeds with a notice. As Internal is then the only group
that gets them, a run that can't add its build to it fails. Any other name in
the list fails the runs of every platform, so a misspelt one never lets a build
through.

```sh
gh variable set TESTFLIGHT_INTERNAL_ONLY --repo ai-ecoverse/sliccy-browser --body visionos  # pause
gh variable delete TESTFLIGHT_INTERNAL_ONLY --repo ai-ecoverse/sliccy-browser               # resume
```

Set it before the push it is for. Resuming sends only later builds to Public.
One made during the pause goes there by hand, with the What to Test it already
has:

```sh
ASC_KEY_ID=… ASC_ISSUER_ID=… .github/fork/testflight.py distribute --platform visionos --build <number>
```

Each build's What to Test names only the changes since the build before it,
paused ones included, so Public's testers don't see the notes of a paused build
that is never sent to them.

`testflight.py builds` lists the newest builds and their states, and
`distribute --dry-run` reads everything and says what it would change, for the
Vision Pro or Mac build with `--platform visionos` or `macos`. Both take the key as
`build-ios.sh` does.

The secrets live in the `testflight` environment, which only `main` deploys
to:

| Secret | Holds |
| --- | --- |
| `ASC_KEY_ID` | The App Store Connect API key's ID; the key needs the App Manager role |
| `ASC_ISSUER_ID` | The key's issuer ID |
| `ASC_KEY_P8_BASE64` | The key's `AuthKey_<id>.p8`, base64-encoded |
| `SLICCY_DISTRIBUTION_P12_BASE64` | The team's Apple Distribution certificate and private key as a `.p12`, base64-encoded |
| `SLICCY_DISTRIBUTION_P12_PASSWORD` | The `.p12`'s password |
| `SLICCY_APP_STORE_PROFILE_BASE64` | Sliccy Browser App Store, base64-encoded |
| `SLICCY_SHARE_APP_STORE_PROFILE_BASE64` | Sliccy Browser Share App Store, base64-encoded |
| `SLICCY_MAC_APP_STORE_PROFILE_BASE64` | Sliccy Browser Mac App Store, base64-encoded |
| `SLICCY_MAC_INSTALLER_P12_BASE64` | The team's Mac Installer Distribution certificate and private key as a `.p12`, base64-encoded |
| `SLICCY_MAC_INSTALLER_P12_PASSWORD` | That `.p12`'s password |

The run warns 30 days before a certificate or profile it uses expires and fails
once one has: renew it and replace its secret.

## Apple Vision Pro

The iOS app target also builds for visionOS, natively rather than as the iPad
app in compatibility mode. `testflight visionos` archives that build and
uploads it as a visionOS build of the same app, whose record in App Store
Connect lists visionOS as a platform beside iOS.
`device` installs on a paired Vision Pro as it does on an iPhone.

.NET has no visionOS runtime, so the visionOS build links the iOS NativeAOT
core against the iOS SDK and `.config/mise/tasks/package/apple-core.py`
marks the library as built for visionOS. What visionOS lacks, the app goes
without there: Apple Translation, the web browser passkey manager, the
default-browser status, haptics and Liquid Glass, which the system's material
stands in for.

Build it with Xcode 27.2 or newer, as the TestFlight workflow does: on a Vision
Pro with visionOS 27.4, the build made with Xcode 27.1 told websites there is no
WebXR, and the same WebXR code built with Xcode 27.2 works there. The simulator
doesn't show the difference.

## Signing

The build signs manually, so it needs no account signed in to Xcode. The
signing Mac needs the team's Apple Development and Apple Distribution
identities in its keychain and these profiles in
`~/Library/Developer/Xcode/UserData/Provisioning Profiles`:

| Profile | Type | App ID |
| --- | --- | --- |
| Sliccy Browser Development | iOS App Development | `ai.sliccy.browser` |
| Sliccy Browser Share Development | iOS App Development | `ai.sliccy.browser.share` |
| Sliccy Browser App Store | App Store | `ai.sliccy.browser` |
| Sliccy Browser Share App Store | App Store | `ai.sliccy.browser.share` |
| Sliccy Browser Mac App Store | Mac App Store | `ai.sliccy.browser` |

The app's App ID has iCloud (CloudKit, with the `iCloud.ai.sliccy.browser`
container) and Push Notifications. A development profile lists the devices it
installs on, so a new device needs the profile made again. Profiles expire
after a year. Each iOS profile covers visionOS
as well. The Mac app's upload also needs the team's Mac Installer Distribution
identity, which signs its package.

## What's still Crest's

- The `crest://` hand-off scheme, so on a device with both apps iOS may hand
  shared links to either.
- What the core names on its own: the default Space template keeps Crest's
  navy look, and the few labels the core sends as the bare word Crest, such
  as the sender of a page's alerts, keep it, since the word alone also names
  the emblem.
- The colors the core works out from its own palette: the room setup's window
  sits in, which softens toward Crest's parchment and slate, the ink a Space's
  symbol takes where its own color can't be told from what it lies on, the
  ground of a tab card, and the tiles of Settings' pages.
- The feedback link, which points at Crest's community.

## Microsoft Intune

A build of the iPhone and iPad app with an Entra client ID links the Intune App
SDK and MSAL, so an organization that manages its people's apps with Intune can
manage Sliccy Browser too. The client ID comes from `SLICCY_INTUNE_CLIENT_ID` or
from `Fork/Sliccy/Intune/client-id`, which git ignores; without one the build is
the one above, with no Intune at all. The Mac app never links it, and neither
does the Vision Pro app, since the SDK has no visionOS build.

```sh
SLICCY_INTUNE_CLIENT_ID=… Fork/Sliccy/build-ios.sh device <udid>
```

`build-ios.sh` then fetches the SDK release `Intune/fetch-sdk.sh` pins into
`Fork/Sliccy/.vendor`, generates `SliccyIntune.xcodeproj` from
`Intune/project.yml` (Crest's project with the SDK, MSAL and `Intune/Sources`
compiled under `SLICCY_INTUNE`), and builds that. `brand.py --intune-client-id`
adds what the SDK reads: `IntuneMAMSettings` with multi-identity, the MSAL
redirect `msauth.ai.sliccy.browser://auth`, the `-intunemam` twin of each URL
scheme, the schemes the SDK queries, a scene configuration, and the
`com.microsoft.intune.mam` and `com.microsoft.adalcache` keychain groups.

The Entra app registration needs the iOS redirect URI above for the bundle
identifier `ai.sliccy.browser` and the delegated permission
`DeviceManagementManagedApps.ReadWrite` of Microsoft Mobile Application
Management. An organization consents to the app and adds `ai.sliccy.browser`
to an app protection policy before its accounts count as managed.

### The Work Space

Settings offers **Sign In with Work Account**. Once Intune enrolls the account
and its organization targets it with policy, the device gets a Work Space; an
account the organization doesn't manage gets none, and is removed again.

**Where it is kept.** Everything of it lies in `ManagedSpace`, a folder beside
the core's library: a library of its own in the same format, with its recovery
copies (`ManagedSpaceStore`), its tabs' state, its session cookies and its
downloads, which the Files app never shows. Intune protects that folder and the
Space's website data, which WebKit keeps in a store of its own, for the account.
The app leaves both out of backups; Intune does that too, but only when the
policy says so. The shared library names the Space only by the identities of its
windows and tabs. A second folder, `ManagedSpaceRecord`, holds what has to stay
readable when the first one isn't, and is out of backups too: `record.json`, with
the random identities of the Space, its profile and a wipe under way, and
`account.json`, a salted digest of the account's object ID, which only tells
whether another account signed in. Neither holds a name, an address or a tenant.
A wipe needs the first alone, and nothing of the account: Intune says when to
wipe. Pictures of the Space's tabs and its site icons aren't kept, and it saves
no passwords, which iCloud Keychain would sync.

**When it opens.** The core never looks for the folder by itself. The app asks,
before its first window, and only for the account Intune says is managed. When
the files can't be read, as while the device is locked or Intune refuses it, the
app opens without the Work Space, says so, changes nothing in the folder, and
asks again after an unlock, a sign-in or when it comes back to the front. A build
without Intune neither opens nor deletes it.

**Saving.** A save that changes both writes the shared library first and the
Work Space's after it, each whole or not at all. A crash between the two leaves
the Work Space one save behind. That's safe, since no tab or folder ever moves
between them.

**What reaches it.** It never syncs, joins no group, and no tab, folder or page
moves into it or out of it. Exports, shortcuts, the Focus filter, agents, the
DevTools port, tab sharing and Send to Mac leave it out, and a page in it gets
none of what SLICC's page gets: no port, no fetch from any site, no folders and
no vault. Another Space's search doesn't find its tabs. Its tabs don't load by
themselves after a launch. Each window that shows it runs under the account's
policy, which decides about copying, sharing and saving; every other Space and
private browsing run unmanaged. Links from the organization's managed apps open
in it.

**Wiping it.** Removing the account, a wipe from the organization, or its word
that it no longer manages the account deletes the Work Space, whether or not its
files can be read. `ManagedSpaceRecord` says so first, then the folder goes, then
the website data, cookies and keys, then what the shared library holds of it. A
wipe that was interrupted finishes at the next launch, before anything of the
Space opens. An account Intune merely can't vouch for right now deletes nothing.

The share extension doesn't link the SDK.
