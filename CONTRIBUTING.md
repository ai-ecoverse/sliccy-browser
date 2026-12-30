# Contributing to Crest

Crest is licensed under the Mozilla Public License 2.0. Contributions are
accepted under the same license. The Crest name and visual identity remain
covered by [`TRADEMARKS.md`](TRADEMARKS.md).

## Who can contribute code

Anyone can have one pull request open at a time. Vetted contributors can have
more open at once. To become one, message Paul on
[Discord](https://discord.gg/gjrM5qMB6x) so you can talk it through first.
The basic requirements:

- You are a developer with some background building software.
- You understand C# and SwiftUI.
- You may use AI tools, but not to cover for experience you don't have. You
  must be able to explain every line you submit.

Approval is at the maintainer's discretion and can be revoked at any time.
The maintainer reviews every pull request, including one from a vetted
contributor, before it merges. Pull requests from contributors who aren't
vetted are reviewed as time allows.

Everyone is welcome to report bugs in GitHub Issues and to discuss ideas on
r/CrestBrowser and Discord.

## Local setup

1. Install Xcode with SDKs supporting the macOS 15.0 and iOS 26.1 deployment targets. `swift-format` ships with Xcode; the checks call it through `xcrun`.
2. Install [mise](https://mise.jdx.dev); building in Xcode needs it too, since the core's build phases run through `Config/mise-run.sh`, which gives them mise's Python. It pins every other tool: the .NET SDK in `global.json`, and Node.js, Python, Rust and XcodeGen in `.config/mise/config.toml`.
3. From the repository root, run `mise trust`, then `mise install`. If your shell sets `CARGO_HOME` or `RUSTUP_HOME`, also set mise's `rust.cargo_home` and `rust.rustup_home` settings to the same folders in your global mise config: Xcode's build phases don't see your shell's variables, and the core build needs mise's Rust when it compiles the content filter from source.
4. Run `mise run bootstrap`. It generates the contract sources, which the repository does not track, and the Xcode project. Run it again after pulling or switching branches; building the core also regenerates the contract sources.

`mise tasks` lists the other tasks, and `mise tasks --hidden` adds the ones CI, Xcode and MSBuild run. Each is its own executable file under `.config/mise/tasks/`, and its folder is its namespace: `lint/dotnet.sh` is `mise run lint:dotnet`, and a folder's `_default` file is the folder's own task, so `notes/_default.py` is `mise run notes`.

- A task is a bash file, `.sh`, starting with `#!/usr/bin/env bash`, unless its logic suits Python better. Keep it compatible with the bash 3.2 that macOS ships and clean under `shellcheck -S warning`.
- A task whose logic suits Python, such as `bootstrap/_default.py`, is a `.py` file starting with `#!/usr/bin/env python`, or `python3` for a macOS-only one.
- `#MISE` lines under the shebang give its description and dependencies, and `#USAGE` lines its arguments, so `mise run <task> --help` describes it. A command with subcommands, such as `mise run version next` or `mise run filter lock --check`, is one Python task that parses its own arguments and sets `raw_args=true` instead, so it answers `--help` itself; it may import its logic from `.config/mise/lib/`. No task only hands its arguments to another script: a bash task that runs one exists for what it adds, such as defaults, environment, a `dir`, a `lock` or `sources` and `outputs`. A task runs from the repository root.
- A task that needs macOS starts with a check that fails elsewhere, and is listed in `.config/mise/config.not-macos.toml`, the config environment `.config/miserc.toml` loads off macOS, so Linux and Windows don't list it.
- A check `mise run check` should run carries `tags=["check"]`. A task only CI or a build calls carries `hide=true`. A task that rewrites files from others declares them as `sources` and `outputs`, so mise skips it while they are unchanged; `mise run --force` runs it anyway. Tasks that share state outside the checkout, such as the Chromium workspace, take the same `lock`.

On Windows, tasks run in Git Bash, which Git for Windows installs: put its `bin` directory ahead of `C:\Windows\System32` on `PATH`, so mise does not start WSL's `bash.exe` instead. Working inside WSL is working on Linux, where every task but the native Windows ones runs.

A task file is also an ordinary script, so a build without mise on its PATH, such as MSBuild or a self-hosted engine builder, runs it by its path. `.config/mise/lib/` holds only the Python modules the tasks share, which have no command line of their own (a task is theirs, as `version` is `crest_version.py`'s); code only one task runs lives in that task. `desktop:parity` is a Swift task, whose `//MISE` lines do the same; mise keeps a `.swift` extension in a task's name, so `desktop:parity` is its alias. `.config/mise/tests/` holds the tasks' tests. Some task and library files are engine or content filter inputs, so any edit to one, even a comment, or a move needs a new engine or filter published: see [`CrestEngines/Chromium/README.md`](CrestEngines/Chromium/README.md) and [`CrestCore/native/ContentFilter/README.md`](CrestCore/native/ContentFilter/README.md).

The desktop shell for Windows and Linux lives in `CrestDesktop/`: its
interface is TypeScript and Svelte, drawn inside Crest's Chromium. Working on
the interface needs only Node.js 24 and the .NET SDK, on any system, through
the development bridge; building its Chromium engine needs a Windows machine.
[`CrestDesktop/README.md`](CrestDesktop/README.md) covers both.

Building the `Crest` scheme produces the WebKit composition of the Mac app. The
published Mac app also packages a prebuilt Chromium engine; see
[`CrestEngines/Chromium/README.md`](CrestEngines/Chromium/README.md) before
changing engine inputs.

`project.yml` is authoritative, and `Crest.xcodeproj` is generated from it and not tracked (only its `Package.resolved` is). Do not change target membership or build settings in Xcode, because the next `mise run bootstrap` replaces those changes.

## Validation

Run `mise run check` for the fast repository checks: architecture, public source, licenses and release notes.

Run `mise run lint:repository identity` after product metadata or persistent identifier changes. Run `mise run lint:repository cache-hygiene` after building or testing, and run `mise run validate` for the macOS and iOS unit gates. The validation task reuses one temporary Derived Data directory and removes it on success, failure, or interruption.

For desktop interface changes, run `npm run typecheck` and `npm run build` in
`CrestDesktop/ui`, and `dotnet test` for the core it links.

After changing a contract type in `CrestCore`, regenerate the codecs and models
built from it. The repository does not track them.

```sh
mise run generate          # rewrite the stale files
mise run generate --check  # fail when a file is stale, writing nothing
```

Never edit a generated file by hand. `mise run lint:dotnet` and the Apple
builds run the same check, and the generator rejects any option it does not
know before writing anything.

For repository-only changes, run `mise run lint:architecture` and
`mise run lint:swift`; use `mise run lint:swift --base main` to include committed branch
changes in the formatting check.
`mise run audit:periphery` repeats the dead-code evidence audit across every
app scheme and configuration when Periphery is installed. Its output never
justifies deletion without reference, build, and test proof. See
[`Documentation/RepositoryGuardrails.md`](Documentation/RepositoryGuardrails.md)
for the enforced contracts and current exact exemptions.

**Build Crest** runs on pull requests and pushes to `main`, and can also be
dispatched manually. It checks source, core tests and analyzers, architecture,
scripts, Swift formatting, native contracts, macOS and iOS builds, the desktop
interface and the core on Windows, and the Help Center. Pull requests and
direct pushes build the apps their changed files can affect. The Apple builds
wait for a pull request to be ready for review and skip the push that merges
it. Shared checks run on every change. **Build and validation checks** reports
the combined result of the selected jobs.

Automatic Development and Nightly releases compare the source with the last
build each platform shipped on that channel. Windows Development is opt-in
and publishes Setup under a `windows-development-*` tag with its own notes
and signed feed. Stable tags and manual dispatches select channels explicitly.
Release publication validates the exact source SHA before packaging the
selected products.

Run `mise run audit:licenses` whenever a package, website dependency, copied
source file, font, or other third-party asset changes. New runtime dependencies
must have a redistributable license and a preserved notice before they land.

Mac builds are universal: arm64 and x86_64, built on Apple silicon. New Mac targets, destinations, and scripts build both.

## Community and planning

Use [r/CrestBrowser](https://www.reddit.com/r/CrestBrowser) to discuss early
ideas, user questions, and compatibility experiences before they become
actionable engineering work. Use GitHub Issues for reproducible bugs and
concrete outcomes. The public
[Crest Roadmap project](https://github.com/orgs/crest-browser/projects/1) and
release milestones summarize planned work. Every open issue appears on the
project, and new ones start under **Not reviewed**. That section is not a plan:
only the maintainer moves an issue into a planned section or a release, so
opening an issue or a pull request doesn't commit to building it.
[The roadmap](Documentation/ROADMAP.md) is generated from public GitHub issues
with `mise run roadmap --write`. The renderer updates only its marked section,
preserving the platform notes.

See [SUPPORT.md](SUPPORT.md) for reporting routes and
[GOVERNANCE.md](GOVERNANCE.md) for the current ownership and decision model.

## Change discipline

- Keep SwiftUI presentation native and adaptive.
- Preserve exact Space isolation for website data, credentials, history, tabs, settings, and synchronization.
- Cover important behavioral contracts with focused regression tests. Review visual appearance, layout, and animation in the running app.
- Keep build products, diagnostic captures, audit reports, submission packets, user state, credentials, signing exports, and local environment files out of Git. Documentation should help public users and contributors; keep private planning and machine-specific instructions local.
- Do not add task-specific Markdown results or closeout reports, including under Documentation, or upload them as release or issue attachments. Summarize validation in the task or issue discussion. Keep necessary local evidence outside the checkout; maintained docs should describe lasting behavior and instructions, not dated test totals or cleanup narratives.
- Keep personal editor and coding-assistant state local. The tracked exceptions are the root `AGENTS.md` and the `crest-contribution` skill; `lint:public-source` rejects everything else.

## AI-assisted contributions

You may use AI tools. Any change an AI tool helped produce must follow the
[`crest-contribution` skill](.agents/skills/crest-contribution/SKILL.md),
which carries the code style, architecture, UI, test, verification and
writing rules a reviewer will hold the change to. Claude Code discovers it
through `.claude/skills/crest-contribution`, Codex through `.agents/skills`,
and every other agent is pointed to it by [`AGENTS.md`](AGENTS.md). Load it
before the agent changes anything and keep it loaded while it works.

The pull request template has an AI usage section with two boxes: that AI
tools helped, and that the skill was run and its output reviewed. The
**Contribution checks** workflow fails a pull request that ticks the first
without the second, or that removed the section. Dependabot's pull requests are
exempt. You remain responsible for understanding, validating and explaining
everything you submit.

Pull requests never set Crest's version. Versions use complete `X.Y.Z`
semantic versioning, and each commit on `main` takes its version from git:
`Config/Version.xcconfig` holds the release line's anchor version, and every
later commit on main's first-parent history counts one patch past it
(`mise run version` prints the version of `HEAD`). Pull
requests therefore merge in any order without re-bumping. A branch shows the
version of its merge base with `main`, and local and Xcode builds show the
anchor version with build `1`.

Opening a major or minor release line is a separate release decision. Use
`mise run version set --release X.Y.Z` only when that line has been
explicitly approved. The release workflows own distributed integer build
numbers while the repository keeps build `1` as its local fallback.

A pull request that changes app code adds its release notes as one new
fragment, `Documentation/ReleaseNotes/changes/<slug>.json`:

```json
{
  "entries": [
    { "id": "sidebar-long-folder-scroll", "category": "fixed", "message": "…", "platforms": ["mac"] }
  ]
}
```

Its entries belong to the version of the commit that merges it; a pull
request with several fixes lists one entry for each. Each entry has a unique
lowercase kebab-case `id`, a `category` and a `message`. Choose `new`,
`improved`, or `fixed` for public notes and write the message as a concise
user-facing outcome. Use `internal` to record architecture, release, or
tooling work that should not appear to users. Add `"platforms"` listing
`mac`, `ios`, `windows` or `linux` when a change reaches only those
platforms; an entry without it reaches every platform, the desktop shell for
Windows and Linux included, so a change only the Apple apps receive lists
`["mac", "ios"]`. An entry
never changes, moves or goes away once it is on `main`. Documentation and the
repository's own tooling need no fragment. The **Version and release notes**
check enforces these rules on every pull request; run it locally after
committing:

```sh
mise run notes:check
```

Keep commits focused and use a Conventional Commit subject such as `refactor(settings): adopt native split navigation`. Commit subjects remain useful development history, but release copy comes from the release notes. A Stable version's curated write-up is a file on `main` holding only `release`, named for the released commit's version (`Documentation/ReleaseNotes/<major>.<minor>/<version>.json`). The released commit adds it, or a later commit does, and the released commit receives an annotated `vX.Y.Z` tag; an App Store release receives an `ios-vX.Y.Z` tag, which a workflow pushes once the version is live. Do not invent historical release tags.

## Developer Certificate of Origin

Crest uses the [Developer Certificate of Origin 1.1](https://developercertificate.org/).
Sign off each commit with `git commit -s` to certify that you have the right to
submit the contribution under this project's license. The sign-off is a commit
trailer, not a transfer of copyright:

```text
Signed-off-by: Your Name <you@example.com>
```

The **Contribution checks** workflow fails a pull request when any of its
commits lacks the trailer. Merge commits are skipped, and pull requests
opened by bots or by the repository owner are exempt.
