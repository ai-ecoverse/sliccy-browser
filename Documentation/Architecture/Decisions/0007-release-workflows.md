# 0007. Release workflows

Status: Accepted

## Context

Crest publishes the Mac app through Developer ID with Sparkle feeds on the `updates` branch, the Windows app as an Inno Setup installer with its own feed, and the iPhone and iPad app through TestFlight and the App Store, on Development, Nightly and Stable channels. Releases run in GitHub Actions from a public repository, so they must never execute unreviewed code with release secrets, must not lose a queued Stable release, and must work within GitHub's and Apple's constraints.

## Decisions

### Releases start from merges into main

A push to main publishes Development only when the pushed commit is the merge commit of a pull request merged into main, and builds that commit with main's own workflow, never the pull request's code. GitHub blocks `pull_request_target` in public repositories, so the release never uses it. Stable publishes from an annotated `v<version>` tag a maintainer pushes at a commit on main's first-parent history; the preflight refuses a tag that isn't `v` plus its commit's version. Code: `.github/workflows/release.yml` (`merge` job), `.github/workflows/release-publish.yml` (`preflight` job).

### Every release waits in one queue that keeps every run

Every release workflow shares the `crest-macos-release` concurrency group with `queue: max`, which keeps every waiting run in order instead of letting a newer one replace it, so no Development run can drop a waiting Stable release, and each preflight allocates its build number after the publication before it has finished. Only a run that publishes joins the queue, so a direct push to main, including a commit made in GitHub's web editor, never waits there. Runs join the queue as their lookups finish rather than in merge order, so a Development run stands aside when a pull request merged after its own has a run that covers both. Code: `.github/workflows/release.yml` (`publish` job `concurrency`, `merge` job), `.github/workflows/experimental-release.yml` (`concurrency`).

### Feed publication retries against a moving branch

The Windows, iPhone and iPad, and Experimental publications push the `updates` branch from their own jobs, so it can move while the Mac release writes it. Each attempt starts again from the branch as it is, regenerates only the feeds that still lack this release, and tries again from there when its push races another. Code: `.github/workflows/release-publish.yml` (`publish` in the `Publish signed Sparkle appcast` step), `.config/mise/lib/release_appcasts.py`.

### Windows publishes Development when Windows changed

Windows publishes only on Development, and only a commit whose desktop changed since the build `appcast-development-windows.xml` offers, so a Mac-only publication leaves pending Windows changes for the next one. A manual run always publishes. Each Windows build has its own `windows-` prerelease, and a published installer is never replaced at its URL. Code: `.github/workflows/release-publish.yml` (`preflight` job), `.github/workflows/windows-release.yml`, `.config/mise/tasks/ci/changed-areas.py` (`--release`).

### Crest writes the Windows update feed itself

Installed Windows builds read a Sparkle-format appcast from the `updates` branch, as the Mac's do: `appcast-windows.xml` for Stable and Nightly and `appcast-development-windows.xml` for Development. Each enclosure is the installer on GitHub Releases, marked `sparkle:os="windows"`, with its length and an Ed25519 signature by the same key that signs the Mac's updates, and Crest's engine checks both before it runs an installer. Sparkle's own `generate_appcast` runs only on a Mac, so Crest writes and signs the Windows feed itself, reading the private key in either of the forms Sparkle's tools accept. Its Ed25519 point decoding follows RFC 8032, section 5.1.3, which makes an encoding with x = 0 and the sign bit set invalid. Code: `.config/mise/lib/windows_update_feed.py` (`feed_item`, `add_item`, `_decompress`, `verify`).

### The Windows installer registers Crest the way Chromium does

Setup installs for the person running it, with no administrator. Crest's registration follows Chromium's own layout (`ShellUtil` in `chrome/installer/util`) with the install mode `windows-branding.patch` gives Crest and no per-user suffix, so the engine finds itself registered and reads whether it is the default browser the way Chromium does: the client `Crest`, the ProgIDs `CrestHTM` and `CrestPDF`, and the app user model ID `Crest`. Code: `CrestDesktop/installer/Crest.iss`.

### The Windows engine builds on a persistent builder that runs only reviewed code

The persistent self-hosted builder executes only reviewed code: main, or a Stable tag on it, which the release preflight checks. A manual run always builds; other runs build only a missing engine. The builder has Windows PowerShell 5.1, not PowerShell 7, so every step names it, and because its `>>` writes UTF-16, which GitHub cannot read in `$GITHUB_OUTPUT` and `$GITHUB_ENV`, those files are appended as UTF-8. Code: `.github/workflows/windows-engine.yml` (`engine` job).

### The Mac engine builds on hosted runners

The Mac engine builds on hosted macOS runners, so no build depends on a person's Mac being awake or having room for Chromium: Blacksmith's, whose minutes Blacksmith sponsors, or GitHub's standard ones, free for a public repository but only three cores. A hosted job stops before six hours, so the build is a chain of jobs: one prepares the source, installs Crest's host and configures both architectures; each architecture then compiles on its own runners at the same time, each job carrying on where the one before stopped (on a 12-core runner one job should finish alone); and the last job merges the universal engine, smoke-tests it and checks it as publishing does. A release that misses its engine publishes it from there; a scheduled update leaves a draft candidate, which merging the update into main publishes as the engine. ADR 0003 covers these builds in detail. Code: `.github/workflows/chromium-engine-hosted.yml`, `.github/workflows/chromium-engine-hosted-chain.yml`, `.config/mise/tasks/engine/hosted.py`.

### Releases publish the universal Mac core

The Xcode build's core phase publishes only the architectures its build asks for. A release, the local install and the review targets publish the universal library holding every architecture with `package:mac-core`. Code: `.config/mise/lib/mac_core.py` (`publish`, `RUNTIMES`).

### Tagging the live App Store version

Apple decides when an approved iPhone and iPad version goes live, so a scheduled workflow checks App Store Connect a few times a day and records the live version as an annotated `ios-v<version>` tag at the commit on main that carries it. Because a tag pushed with the workflow token starts no other workflow, it starts the site refresh itself when it tags. A version counts as live in either `appVersionState` or the older `appStoreState`, which App Store Connect still reports beside it. It uses the repository-scope App Store Connect key, since reading versions needs no more than the Developer role, and signs its JWT with the 64-byte r||s signature JWT requires, converted from OpenSSL's DER encoding. Code: `.github/workflows/app-store-tag.yml` (`Tag the live version`, `Refresh crestbrowser.com` steps), `.config/mise/tasks/release/tag-app-store.py` (`LIVE_STATES`, `raw_signature`).

### iPhone and iPad builds go to TestFlight

Every channel builds the iPhone and iPad app when it changed since the build `testflight.json` on the `updates` branch records, so TestFlight keeps up with Development as the Mac does. Development and Nightly builds go to the internal group alone, because every commit is a new version and external testers get a new version only after Beta App Review; Stable builds go to external testers too. The build shares the Mac's version and build number, and a manual run reserves its own number on the `updates` branch inside the release queue. App Store Connect refuses a build from a beta Xcode for review, so the build refuses one. It exports only for App Store Connect, because Apple grants the Default Web Browser entitlement to App Store and development profiles, not ad hoc ones. Code: `.github/workflows/ios-release.yml` (`identity`, `build`, `testflight` jobs), `.config/mise/tasks/release/testflight.py`.

## Consequences

- Never add a `pull_request_target` trigger or build pull request code in a job that holds release secrets.
- Any workflow that pushes a tag and needs follow-up work must start that work itself.
- Keep every release workflow in the one `crest-macos-release` queue with `queue: max`, and keep feed publication safe to rerun from the current `updates` branch.
- Any new step on the Windows builder must name Windows PowerShell 5.1 and write GitHub's files as UTF-8, and the `engine` job's ref condition must keep it to reviewed code.
- Changing the Windows feed format or signing key affects every installed Windows build, which verifies enclosures before running them.
- Changing the installer's registry layout can break the engine's default-browser detection; keep it aligned with Chromium's `ShellUtil`.
- Never export the iPhone and iPad app for ad hoc distribution; its profile would lack the Default Web Browser entitlement.
