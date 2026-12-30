# Crest distribution

Crest has one official distribution path per platform:

- **macOS:** one app, Crest, with the Chromium and WebKit engines. It is
  distributed directly via GitHub Releases and official Homebrew cask (`crest-browser`),
  signed with Developer ID, notarized by Apple, and updated through Sparkle 2;
- **iPhone and iPad:** TestFlight and the App Store.

There is no Mac App Store build, and no separate WebKit-only download. Keeping
one macOS product avoids incompatible sandbox capabilities, duplicate update
behavior, and user confusion over which build supports extensions.

The Homebrew cask fetches un-modified binaries from GitHub Releases, 
thus it is still updated through Sparkle 2. 

Crest 0.14 opened the release line with `MARKETING_VERSION = 0.14.0`, and its
first stable tag is `v0.14.0`; later releases on the line, such as security
updates, follow as `0.14.x` with tags such as `v0.14.1`. User-facing release
copy calls it Crest 0.14. Mac requires macOS 15 or later on Apple silicon or
Intel, as one universal app; iPhone and iPad remain WebKit apps with 26.1
deployment targets. The packaged Mac app and Sparkle feed take the higher
minimum macOS version required by the engine and the native UI framework.

The release build downloads a prebuilt Chromium engine instead of compiling
Chromium. Each engine is published once as a `chromium-engine-<key>` release,
keyed by its inputs; see "Releasing" in
[the Chromium engine README](../CrestEngines/Chromium/README.md). When a commit's
engine is missing, the **Ensure Chromium engine** job builds and publishes it on
hosted macOS runners if `CHROMIUM_CI_ENABLED` is set, and otherwise stops the
release before signing.

## Release channels

| Channel | Trigger | GitHub Release | Sparkle channel |
| --- | --- | --- | --- |
| Stable | Push an exact `v<marketing-version>` tag | `v<version>`, Latest, non-prerelease | Default |
| Nightly | Daily schedule or manual dispatch, only when the source commit changes | New `nightly-<version>-<date>-<build>-r<run>.<attempt>` prerelease | `nightly` |
| Development | The push to `main` that merges a PR, or manual workflow dispatch | New `development-<version>-<date>-<build>-r<run>.<attempt>` prerelease | `development` |
| Experimental | Manual dispatch of **Publish experimental macOS release** for a branch | New `experimental-<version>-<branch>-<date>-<build>-r<run>.<attempt>` prerelease | `experimental` |

Browse [Stable](https://github.com/crest-browser/Crest/releases?q=prerelease%3Afalse),
[Nightly](https://github.com/crest-browser/Crest/releases?q=prerelease%3Atrue+%22Nightly+builds%22), or
[Development](https://github.com/crest-browser/Crest/releases?q=prerelease%3Atrue+%22Development+builds%22).
The README links to every channel, and each release's notes link to its own
channel. GitHub's
[release search](https://docs.github.com/en/repositories/releasing-projects-on-github/searching-a-repositorys-releases)
accepts `prerelease:false`, `prerelease:true "Nightly builds"`, and
`prerelease:true "Development builds"` to filter channels using their release-note
descriptions.
Only stable releases receive GitHub's Latest designation. Manual dispatch of
**Publish macOS release** offers development and nightly; stable publication
requires a tag push. Experimental builds test a branch before it reaches `main`.

**Publish macOS release** also runs on pushes to `main`, and publishes
Development when the pushed commit is the merge commit of a PR merged into
`main`, including PRs from forks. Its first job looks the PR up from the
commit, or from the `(#N)` GitHub adds to a merge's subject when that lookup
lags, tries again for a while when GitHub doesn't list a fresh merge yet, and
requires the PR's merge commit to be the pushed commit. Only then does the run
join the serialized publication queue and call `release-publish.yml`, which
builds that merge commit with `main`'s own workflow and the existing
`production` environment; it never checks out the PR's own code. When another
PR has merged into `main` since, the run stands aside, because the newer
merge's run publishes both. A direct push to `main`, including a commit made in
GitHub's web editor, publishes nothing and never joins the queue, so it cannot
replace a publication waiting there. GitHub runs no push workflow for a commit
whose message asks it to skip CI, such as `[skip ci]`, so a merge with such a
message needs a manual Development dispatch. The release never uses
`pull_request_target`, which GitHub's default Actions policy blocks in public
repositories from 2 December 2026.

A build's marketing version is its commit's version, which
`.config/mise/lib/crest_version.py` computes from git: the anchor version in
`Config/Version.xcconfig` plus the number of commits on main's first-parent
history since the anchor. Pull requests never change it, so every commit on
`main` has its own version, rising in merge order. The preflight computes it
once, as its `marketing_version` output, and passes it to both `xcodebuild`
runs and the release notes, so the Development, Nightly, and Stable builds of
one commit share it. An experimental build takes the version of its branch's
merge base with `main`, so the Development build it hands over to is always
newer. Crest refuses an update that isn't newer than the copy it runs, so the
preflight stops a publication whose version isn't above everything the
channel's appcast offers, unless the commit is the one the channel already
publishes; an experimental build is compared only with its own branch's builds,
which it may tie. A Stable tag must be `v` plus its commit's version, on a
commit on main's first-parent history. **Publish iOS build** builds the iPhone and iPad app with the same version. Local and Xcode builds show the anchor version with build `1`.

Distributed build numbers add the GitHub Actions run number to Crest's
public-repository build epoch. The epoch keeps Sparkle ordering strictly
increasing across the repository migration; the run number keeps every
subsequent published update newer than the prior build. Preflight also reads
every signed appcast and raises the build number above every published build,
so retries and delayed runs cannot publish an update that Sparkle considers older.

The release workflows write the appcasts to the `updates` branch, and the
**Publish update feeds** workflow publishes that branch to this repository's
Pages site after every release run. Crest reads the appcast at:

`https://updates.crestbrowser.com/appcast.xml`

Development builds use a separate signed feed so frequent commits cannot prune
stable or nightly entries:

`https://updates.crestbrowser.com/appcast-development.xml`

Builds older than 0.10.141 read the same files straight from the branch, at
`https://raw.githubusercontent.com/crest-browser/Crest/updates/`, so the
`updates` branch keeps every feed current for them.

Experimental builds use `appcast-experimental.xml`. Each feed also has a
`-webkit` twin, such as `appcast-webkit.xml`, which WebKit-only builds of Crest
read. Those twins now offer the same Crest installer, so a WebKit-only copy
updates into the dual-engine app on its next check.

The `updates` branch is workflow-owned. It contains the appcasts, a short
README, `release-note-publication.json`, whose independent stable, nightly,
and development cursors record the last successfully published catalog entry,
and `testflight.json`, which records the newest iPhone and iPad TestFlight build.
Every build gets its own GitHub Release and retains its assets. Nightly and
development tags include the version, UTC date, build number, workflow run, and
attempt, such as `nightly-0.5.25-2026-09-03-1061-r61.1`. Each run and rerun gets
a new tag, even after an interrupted appcast publication, so it cannot overwrite
an earlier attempt's installer. Release titles put the
channel first and include the version, date, and build. Each release therefore
keeps its actual publication date.

Asset filenames start with `Installer-`, `Checksum-`, or `Debug-Symbols-`
so their purpose is visible before GitHub truncates the remaining name.
Every filename carries the version; prerelease filenames also include the UTC
date and source commit. The workflow never moves existing channel tags or
deletes older releases. Existing `nightly` and `development` releases remain
available for old appcast links. GitHub Packages is not part of desktop
distribution.

Before allocating the macOS signing runner, a nightly preflight compares the
current source commit with the last nightly in the signed appcast. The appcast
is the completed-publication boundary. An
unchanged scheduled or manually dispatched nightly succeeds without building,
notarizing, creating a release, or advancing an appcast. If no nightly appcast
exists, preflight builds even if a GitHub Release exists, because that release
may belong to an interrupted publication.

Release notes come from `Documentation/ReleaseNotes`. Every pull request that
changes app code adds a fragment under `changes/` with its entries, each with a
stable ID, category, and purpose-written message, and they belong to the
version of the commit that merges it. The per-version files hold the versions
from before then and the Stable write-ups. A Stable release publishes its
version's curated write-up as `main` has it when the release runs. Other releases read the
selected channel's cursor, group the later public entries that reach the Mac
into New, Improved, and Fixed highlights, omit `internal` entries, and limit
long ranges to the 12 most recent highlights. Because entry identity and cursor
position are independent of commit hashes, rebases and other history rewrites
do not repeat published copy or block a nightly. The same concise notes appear
on GitHub and in the appcast, and each links to the release's page on the
product site.

The apps show no release notes of their own. What's New in Settings › About
opens the running release's page, and the Mac's update card opens the page of
the update it offers, each in a new tab. After an update on the Mac or
Windows, the first window opens the new release's page; the core keeps the
release each device launched last and decides when a launch follows an update.
**Open What's New after an update** in Settings › About, on by default, turns
that off.
iPhone and iPad open no page after an update, since the App Store and
TestFlight say what changed.

The product site, built from
[crest-browser/crestbrowser.com](https://github.com/crest-browser/crestbrowser.com),
renders its release notes from the history `release:history`
exports from the same files, the release tags and the `updates` branch.
Crest's **Refresh crestbrowser.com** workflow starts the site's deploy after
every release run and every manual iOS build, on an `ios-v` tag, when the Help
Center or the release notes change, and once a day. The site has a page for every Stable, Nightly, and
Development release at
`https://crestbrowser.com/releases/mac/<channel>/<version>/`, and for iPhone and
iPad, App Store releases from `ios-v<version>` tags and a TestFlight timeline of
every upload `testflight.json` recorded, each covering the versions since the
upload before it, at
`https://crestbrowser.com/releases/ios/<app-store|testflight>/<version>/`. Each
page shows that release alone, with `release.json` beside it, and links to its
place in the channel's timeline at `/releases/<platform>/<channel>/`, which
holds every release in full. An address for a version without its own page goes
to the release that contains it, then to the channel.

The site's credits page, `https://crestbrowser.com/credits/`, is built in the
site repository from its `data/credits.json`, Crest's GitHub contributors and the
Patreon campaign; that repository's README explains who it lists and how to
change a listing.

## Publication order

Before publication, run the affected retained app tests and release-script
contract tests locally for the exact commit, following the
[repository guardrails](RepositoryGuardrails.md). The production workflow follows
these steps:

1. validate the exact source SHA through the checks of the reusable
   **Build Crest** workflow (the build job below builds the Mac product, so
   the workflow's app builds are skipped here) and find the Chromium engine for
   its engine key, publishing a merged update's candidate engine or building
   it on hosted macOS runners when it is missing and engine builds are enabled.
   Signing waits for both;
2. meanwhile, in a job without signing secrets, regenerate the project, check
   version metadata, product identity, and cache hygiene, then build the native
   core, which links only a content filter whose build-provenance attestation
   checks, and Crest's interface framework and record the digest of their
   archive;
3. check that digest, then import the Developer ID identity into a temporary
   keychain and decode the release provisioning profile;
4. resolve Crest's production CloudKit, push, and keychain entitlements from
   the `Crest` target's entitlements file and Release build settings, refusing
   anything the profile doesn't grant or a certificate it doesn't list;
5. download and checksum the Chromium engine, and package the core and
   interface with it as `Crest.app`, signed with hardened runtime and those
   entitlements;
6. verify the app's signature, bundle identifier, update channel, and build
   number;
7. notarize and staple the app;
8. create, sign, notarize, staple, and Gatekeeper-check the disk image;
9. publish the build-provenance attestation, then the GitHub Release with the
   disk image, checksum, and dSYM;
10. sign the Sparkle appcast and its `-webkit` twin, advance only that channel's
    release-note cursor, and publish them in one `updates` branch commit after
    the release assets exist;
11. once `CREST_WINDOWS_RELEASES` is `true`, a Development publication whose commit changed what Windows ships since the build `appcast-development-windows.xml` offers packages, signs and attests Crest for Windows from the same commit, with its Windows engine built on the Windows builder when missing, stages Setup on its own `windows-` prerelease, and signs it into that feed;
12. build the iPhone and iPad app of the same commit with **Publish iOS build** when it changed since the last TestFlight upload (see "iPhone and iPad builds").

If any signing, notarization, appcast, or branch-push step fails, neither the
appcast nor its release-note cursor advances. An update therefore never points
at an absent or unverified disk image, and the next successful attempt retains
all unpublished release-note entries.

Publication is safe to repeat after an interrupted GitHub request
(`release:recover-macos-installer`). When an earlier attempt left a draft, the
next one keeps the assets whose digests match its build, uploads the missing or
mismatched ones again, refuses a draft that holds anything else, and makes the
release public only once all three match. A public release is never changed: a
retry downloads its disk image, checks its checksum, attestation, signature,
version and channel, and publishes the feeds that still lack it. Older releases
and their assets remain downloadable after the new signed appcast is pushed. If
a release is created but its appcast fails to publish, the next run still uses
the last successfully published channel cursor for release notes and the signed
appcast for nightly deduplication.

When a user chooses Download Update from an available update card, Crest ends
that undownloaded offer and asks Sparkle to check the selected channel again.
It downloads the newly selected compatible build without an extra click. A
failed or cancelled check does not install the old offer. Sparkle continues to
own signature verification, channel filtering, version selection, and installation.
Already downloaded, extracting, or prepared updates retain Sparkle's existing
installation lifecycle.

## iPhone and iPad builds

Every Development, Nightly and Stable publication also builds the iPhone and
iPad app when it changed since the last TestFlight upload, in **Publish iOS
build** (`ios-release.yml`) on a Blacksmith macOS runner, so TestFlight keeps
up with Development as the Mac's Development channel does. A publication in
which only the iOS app changed runs no Mac or Windows job: it creates no GitHub
Release and leaves the appcasts alone. The build takes its commit's version and
the build number the publication reserves, so every upload's build number is
new, and a later publication of a commit TestFlight already has, or of an
older one, builds nothing. Development and Nightly builds go to Crest
Internal alone; every commit is a new version, and external testers get a new
version only after Beta App Review. A direct push to `main` publishes nothing,
so the next merge or Nightly carries its iOS changes to TestFlight.

The build job archives CrestMobile with the Apple Distribution identity and the
App Store profiles `Config/AppStoreSigning.xcconfig` names, exports it only for
App Store Connect with `Config/AppStoreExportOptions.plist`, checks the
package's identity, version, and entitlements, and uploads it with `altool`.
Exporting only for App Store Connect matters: Apple grants the Default Web
Browser entitlement to development and App Store profiles, not ad hoc ones. A
second job, `release:testflight`, waits for App Store Connect to process the
build, sets its What to Test to the public iPhone and iPad release-note entries
since the build TestFlight had before, sends it to testers, and records it in
`testflight.json` on the `updates` branch, which the next publication compares
with and whose history the TestFlight release notes list. The record keeps the
newest build, so a run that finishes late never replaces a newer upload, and
the release queue runs one publication at a time. Crest Internal distributes
automatically and receives every upload. Stable builds also go to Early Testers
and are submitted for Beta App Review.

To build a commit by hand, dispatch **Publish iOS build** on it. Its inputs
choose whether to upload to TestFlight, otherwise the package stays a workflow
artifact for three days, and whether to send the build to Early Testers too. A
run for a commit TestFlight already has sends that build on instead of
building again.

The preflight selects iOS only while the `CREST_IOS_RELEASES` repository
variable is `true`. The `CREST_IOS_XCODE` variable can name the Xcode.app to
build with; otherwise the runner's default Xcode builds, and a beta is refused.

The iOS jobs run in the `app-store` environment, which admits `main` and
`v*.*.*` tags, and consume the seven secrets below. They may be configured at
repository scope or in that environment.

| Secret | Purpose |
| --- | --- |
| `IOS_DISTRIBUTION_P12_BASE64` | Apple Distribution certificate and private key exported as an encrypted PKCS #12 archive, then base64 encoded |
| `IOS_DISTRIBUTION_P12_PASSWORD` | Password used for that PKCS #12 archive |
| `IOS_APP_STORE_PROFILE_BASE64` | `Crest App Store` profile for `com.pauldavis.crest`, generated with the Default Web Browser entitlement |
| `IOS_SHARE_APP_STORE_PROFILE_BASE64` | `Crest Share App Store` profile for `com.pauldavis.crest.share` |
| `TESTFLIGHT_API_KEY_ID` | Identifier of an App Store Connect team API key with the App Manager role |
| `TESTFLIGHT_API_ISSUER_ID` | App Store Connect API issuer of that key |
| `TESTFLIGHT_API_PRIVATE_KEY_BASE64` | That key's downloaded `.p8` private key, base64 encoded |

The certificate and both profiles expire after a year, and the build warns 30
days ahead. Renew them together and replace their four secrets.

## GitHub production environment

The release job runs in the `production` environment and consumes the seven
GitHub Actions secrets below. They may be configured at repository scope or in
that environment. Their values are not kept in source, copied into forks, or
exposed to pull-request builds.

| Secret | Purpose |
| --- | --- |
| `DEVELOPER_ID_APPLICATION_P12_BASE64` | Developer ID certificate and private key exported as an encrypted PKCS #12 archive, then base64 encoded |
| `DEVELOPER_ID_APPLICATION_P12_PASSWORD` | Password used for that PKCS #12 archive |
| `DEVELOPER_ID_PROVISIONING_PROFILE_BASE64` | `Crest Developer ID` provisioning profile that grants the direct build access to Apple services |
| `APP_STORE_CONNECT_API_ISSUER_ID` | App Store Connect API issuer used by Xcode and `notarytool` |
| `APP_STORE_CONNECT_API_KEY_ID` | Identifier of the App Store Connect API key |
| `APP_STORE_CONNECT_API_PRIVATE_KEY_BASE64` | Downloaded `.p8` private key, base64 encoded |
| `SPARKLE_EDDSA_PRIVATE_KEY` | Private key used only to sign appcast enclosures |

The corresponding Sparkle public key is embedded in the macOS app. The
Developer ID certificate and Sparkle key should be rotated deliberately, with
the old signing path retained long enough to update installed copies safely.

The **Tag App Store release** workflow reads the three `APP_STORE_CONNECT_API_*` secrets at repository scope, with no environment, so its scheduled runs wait for no reviewer; the key needs only the Developer role to read versions. Windows publishing waits for the `CREST_WINDOWS_RELEASES` repository variable, and the Windows engine builder for `CHROMIUM_WINDOWS_CI_ENABLED`.

## Operator checklist

Before publishing a stable tag:

1. confirm the commit's version (`mise run version --at <commit>`) and that `main` has a write-up in `Documentation/ReleaseNotes` named for it;
2. complete local app and release-script tests for the commit being published;
3. confirm **Build Crest** passed on the intended `main` commit, the latest **Refresh crestbrowser.com** run in Crest is green, and the latest **Deploy crestbrowser.com** run in `crest-browser/crestbrowser.com` is green. The stable release will validate its exact source again;
4. confirm the commit's Chromium engine is published: `gh release view "$(mise run --quiet engine:key tag)"`;
5. confirm all seven release secrets are available to the production job;
6. create and push the exact version tag;
7. inspect the workflow's signature, notarization, Gatekeeper, checksum, and
   attestation results. Distribution packaging stops the release if an engine
   helper is an unknown kind or is signed with the wrong entitlements, or if the
   signed package's engine can't load a page. That check runs the engine on its
   own, so it covers signing and the engine helpers, not Crest's interface;
8. install the published disk image on a clean macOS account, load real pages
   in both engines, and exercise both a manual update check and the normal
   relaunch path. For 0.7, cover an upgrade
   from the previous stable WebKit-only app and an existing Chromium build,
   preserving Space and tab identity, engine profiles, and unsaved-changes prompts.

A new release line starts by setting its anchor with
`mise run version set --release X.Y.Z`; fixes never change the version. Keep
`CURRENT_PROJECT_VERSION` unchanged; the distribution workflows own build
numbers.

A Stable release is either the commit that adds its write-up or an earlier `main` commit whose build has proven itself. For an earlier commit, add the write-up to `main` under that commit's version (`mise run version --at <commit>`), then tag the commit; the release reads the write-up from `main`. To release the commit that adds the write-up: on an up-to-date `main`, `mise run version next` gives the version that commit will have. Write the write-up as `Documentation/ReleaseNotes/<major>.<minor>/<version>.json` holding only `release`, refresh the public roadmap with `mise run roadmap --write`, and review the maintained [iPhone and iPad listing](https://github.com/crest-browser/crestbrowser.com/blob/main/marketing/AppStore/README.md) against the release's mobile capabilities. Commit the write-up and the release documentation together as one commit. Just before pushing it to `main`, fetch and check that `next` still names the file; if `main` moved, rename the file and amend. Wait for a **Build Crest** run on the pushed commit to pass, then create and push an annotated `vX.Y.Z` tag at that same commit. The preflight rejects a tag that isn't `v` plus its commit's version. A write-up pushed under the wrong name is fixed the same way: rename it to `next` in a new commit, push that, and tag it. Pushing the stable tag starts publication: the Mac release, and the iPhone and iPad build of the same commit sent to TestFlight and Early Testers when the app changed. Submitting the App Store build for review and releasing it stay steps in App Store Connect. When Apple releases a version, the **Tag App Store release** workflow pushes an annotated `ios-vX.Y.Z` tag at the commit that carries it within a few hours; the product site then lists it under App Store.

Nightly, development, and experimental builds use the same signing,
notarization, and verification gates as a stable build. Each prerelease retains
its own asset set after the signed appcast has advanced. Development
publication keeps only the latest queued public commit when merges arrive
faster than Apple notarization. Stable, nightly, and development builds default
to their own channel, and experimental builds default to Development. An
existing user choice remains authoritative.

## Local macOS iteration

Maintainers can build and install the dual-engine Release app, packaged the
way the release workflow packages it, without publishing an update:

```bash
mise run install:local-release
```

The command requires Crest's Developer ID identity and provisioning profile in
the local keychain/Xcode profile directory, the .NET SDK, and the GitHub CLI. It
downloads the published Chromium engine matching the checkout's engine inputs
and caches it in `~/Library/Caches/Crest-local-release`. Set
`CREST_CHROMIUM_APP` to a locally built `Chromium.app` to package that engine
instead. It then resolves the production iCloud, push, and keychain
entitlements against the installed profile as the release does, builds the
native core and `CrestChromiumUIProduct`, and packages them with the engine,
signed with hardened runtime. Finally it quits the installed Crest, replaces
`/Applications/Crest.app`, and relaunches it. The app is signed but not
notarized. Builds reuse `~/Library/Developer/Xcode/DerivedData/Crest-LocalRelease`.

The build number defaults to the greater of the installed build number and the
current development appcast. That prevents the current public build from
immediately replacing a local iteration without outranking the next published
Sparkle build. Set `CREST_LOCAL_BUILD_NUMBER` only when a specific local bundle
version is needed.

Merging a PR into `main` automatically starts development publication. Direct
pushes to `main` do not publish or advance an appcast. To publish a separately
validated branch, dispatch **Publish macOS release** with the `development`
channel from that branch.

## Verify a downloaded release

After mounting a published disk image, users and maintainers can inspect it
with standard macOS tools:

```bash
shasum -a 256 -c Checksum-Crest-*.dmg.sha256
codesign --verify --deep --strict --verbose=2 /Volumes/Crest/Crest.app
spctl --assess --type execute --verbose=4 /Volumes/Crest/Crest.app
xcrun stapler validate /Volumes/Crest/Crest.app
```

GitHub's build-provenance attestation and the checksum file provide independent
links from the public workflow run to the exact disk image.
