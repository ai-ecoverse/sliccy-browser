# Crest roadmap

This file summarizes public release outcomes and work that is still outstanding
or intentionally deferred. The live
[Crest Roadmap project](https://github.com/orgs/crest-browser/projects/1) shows
status; release milestones hold the actionable issue descriptions.

## Published releases

- [Crest 0.13.0](https://github.com/crest-browser/Crest/releases/tag/v0.13.0) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/9?closed=1).
- [Crest 0.12.0](https://github.com/crest-browser/Crest/releases/tag/v0.12.0) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/8?closed=1).
- [Crest 0.11.0](https://github.com/crest-browser/Crest/releases/tag/v0.11.0) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/7?closed=1).
- [Crest 0.10.24](https://github.com/crest-browser/Crest/releases/tag/v0.10.24) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/6?closed=1).
- [Crest 0.9.1](https://github.com/crest-browser/Crest/releases/tag/v0.9.1) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/5?closed=1).
- [Crest 0.8.50](https://github.com/crest-browser/Crest/releases/tag/v0.8.50) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/4?closed=1).
- [Crest 0.7.2](https://github.com/crest-browser/Crest/releases/tag/v0.7.2) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/3?closed=1).
- [Crest 0.6.3](https://github.com/crest-browser/Crest/releases/tag/v0.6.3) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/2?closed=1).
- [Crest 0.5.7](https://github.com/crest-browser/Crest/releases/tag/v0.5.7) — [release scope and completed work](https://github.com/crest-browser/Crest/milestone/1?closed=1).

<!-- crest-roadmap-sync:start -->
## Active releases

Release milestones are shown from earliest to latest. The project board holds
the live status for each issue.

### [0.14](https://github.com/crest-browser/Crest/milestone/10)

#### Planned and in progress

- [ ] [bug: PDF printing behaviour different between Cmd + P and the "Printer" icon](https://github.com/crest-browser/Crest/issues/1352)
- [ ] [Address suggestions show a US address as "97201 Portland" instead of "Portland, OR 97201"](https://github.com/crest-browser/Crest/issues/1598)
- [ ] [bug: Agent page snapshot throws on Wikipedia pages](https://github.com/crest-browser/Crest/issues/1936)
- [ ] [bug: Crest Studio's Edge hint sends you to Shape, which has no edge control](https://github.com/crest-browser/Crest/issues/1939)
- [ ] [bug: Web Store install sheet says "Installed in 1 additional Spaces"](https://github.com/crest-browser/Crest/issues/1941)
- [ ] [bug: on webkit, navigating back to the source tab of the current Player in Player crashes crest](https://github.com/crest-browser/Crest/issues/1947)
- [ ] [bug: Laggy sidebar scrolling, crashes, and layout shifts on iPad](https://github.com/crest-browser/Crest/issues/2011)
- [ ] [bug: HTML5 drag-and-drop (e.g. Gmail recipient chips) fails ~95%](https://github.com/crest-browser/Crest/issues/2013)

#### Completed

- [x] [Reveal the collapsed iPad sidebar on pointer hover](https://github.com/crest-browser/Crest/issues/176)
- [x] [feature: Let me turn off the automatic move to WebKit for protected media](https://github.com/crest-browser/Crest/issues/855)
- [x] [bug: Client TLS certificate picker sometimes appears behind the window or not at all (Chromium engine, macOS)](https://github.com/crest-browser/Crest/issues/1198)
- [x] [bug: Built-in ad blocker (Balanced) blocks JW Player and jQuery, breaking embedded video players](https://github.com/crest-browser/Crest/issues/1330)
- [x] [bug: Chrome Web Store install button isn't adopted in German ("Hinzufügen"), install fails with "Image decode failed"](https://github.com/crest-browser/Crest/issues/1917)
- [x] [feature: Ask before moving a page to WebKit for protected video](https://github.com/crest-browser/Crest/issues/1948)
- [x] [bug: Lax cookies dropped on cross-site redirect, breaks Sign in with GitHub on Resend](https://github.com/crest-browser/Crest/issues/1958)
- [x] [bug: Open in Private from a private Quick Window also opens an ordinary window](https://github.com/crest-browser/Crest/issues/2059)
- [x] [bug: A page kept from a Quick Window isn't shown if its original window was closed](https://github.com/crest-browser/Crest/issues/2062)

### [0.15](https://github.com/crest-browser/Crest/milestone/11)

#### Planned and in progress

- [ ] [feature: Add Edit Pinned URL menu option and dialogue](https://github.com/crest-browser/Crest/issues/218)
- [ ] [feature: Double-click a tab to rename](https://github.com/crest-browser/Crest/issues/264)
- [ ] [feature: Github live folders from Arc](https://github.com/crest-browser/Crest/issues/279)
- [ ] [feature: "New Empty Split View" From Zen](https://github.com/crest-browser/Crest/issues/297)
- [ ] [Pointer reappears during playback and the sidebar opens on its own](https://github.com/crest-browser/Crest/issues/304)
- [ ] [Hold-space cursor control doesn't work in the iPhone address bar](https://github.com/crest-browser/Crest/issues/370)
- [ ] [Tab switches Spaces instead of moving between form fields on iPad](https://github.com/crest-browser/Crest/issues/425)
- [ ] [bug: Preserve sidebar state and page state when moving a tab to another window/display](https://github.com/crest-browser/Crest/issues/477)
- [ ] [feature: Open links in Private Browsing from the link context menu](https://github.com/crest-browser/Crest/issues/479)
- [ ] [feature: Support multiple Private Browsing windows](https://github.com/crest-browser/Crest/issues/481)
- [ ] [feature: Add a minimal, borderless Space switcher appearance](https://github.com/crest-browser/Crest/issues/638)
- [ ] [feature: allow configuring mouse + keydown combination for open in split view](https://github.com/crest-browser/Crest/issues/780)
- [ ] [feature: use keyboard with a dot in location bar (iPhone)](https://github.com/crest-browser/Crest/issues/798)
- [ ] [bug: Pages turn white a second after loading in full screen](https://github.com/crest-browser/Crest/issues/934)
- [ ] [bug: blank screen when 2 windows share the same space](https://github.com/crest-browser/Crest/issues/1084)
- [ ] [bug: Chromium tabs and internal Feature Flags stay blank while WebKit loads](https://github.com/crest-browser/Crest/issues/1116)
- [ ] [bug: Archived tabs keep disappearing even with "forever" setting](https://github.com/crest-browser/Crest/issues/1320)
- [ ] [feature: Add Arc-style Cmd-click behaviour for pinned tabs](https://github.com/crest-browser/Crest/issues/1476)
- [ ] [bug: Crash when dragging extension installer onto "My Extensions" page](https://github.com/crest-browser/Crest/issues/1499)
- [ ] [A Peek draws its page in only a small part of the Peek on Mac](https://github.com/crest-browser/Crest/issues/1600)
- [ ] ["Open Page in" the other engine bounces back on a site with a remembered engine](https://github.com/crest-browser/Crest/issues/1604)
- [ ] [Agent right and middle clicks report the wrong mouse buttons and send no auxclick on WebKit pages](https://github.com/crest-browser/Crest/issues/1606)
- [ ] [Picture in Picture can float unexpectedly after you return to Crest's desktop](https://github.com/crest-browser/Crest/issues/1611)
- [ ] [Manual Picture in Picture can be treated as automatic on Chromium, bringing the wrong tab forward](https://github.com/crest-browser/Crest/issues/1612)
- [ ] [A second sign-in sheet stays open on Chromium after answering the first one](https://github.com/crest-browser/Crest/issues/1615)
- [ ] [On iPad, the first tab menu action right after switching Spaces does nothing](https://github.com/crest-browser/Crest/issues/1617)
- [ ] [Chromium pages report a window size equal to the page, which fraud checks flag](https://github.com/crest-browser/Crest/issues/1619)
- [ ] [bug: Granola keeps transcribing after a Google Meet call ends](https://github.com/crest-browser/Crest/issues/1627)
- [ ] [bug: Command-L shows the source tab URL while Peek is open on macOS](https://github.com/crest-browser/Crest/issues/1638)
- [ ] [feature: Add an option to prevent Pinned and Saved tabs from changing URLs when navigating using the address bar.](https://github.com/crest-browser/Crest/issues/1671)
- [ ] [bug: Page alerts block the whole window, and a page can't be stopped from showing more](https://github.com/crest-browser/Crest/issues/1707)
- [ ] [bug: A page's alert stays on screen after switching tabs (WebKit)](https://github.com/crest-browser/Crest/issues/1709)
- [ ] [bug: Cancelling a site's sign-in prompt shows an unexpected-problem page, and the prompt returns on every visit to the tab](https://github.com/crest-browser/Crest/issues/1712)
- [ ] [bug: Crest leaves a copy of itself in the temp folder after a crash or force quit](https://github.com/crest-browser/Crest/issues/1730)
- [ ] [feature: Ask before sync closes a large number of tabs](https://github.com/crest-browser/Crest/issues/1807)
- [ ] [bug: menus on iPad show “No Menu Items”](https://github.com/crest-browser/Crest/issues/1918)
- [ ] [bug: Page stays black after exiting iframe element fullscreen until a tab or window visibility change (macOS, 0.12.0)](https://github.com/crest-browser/Crest/issues/1924)
- [ ] [feature: Configure Tab Unloading aggressiveness](https://github.com/crest-browser/Crest/issues/1964)
- [ ] [bug: keyup sometimes never reaches Chromium pages, so keys get stuck in games](https://github.com/crest-browser/Crest/issues/1965)
- [ ] [iPhone: running out of memory while moving a large list between the core and the app stops Crest](https://github.com/crest-browser/Crest/issues/1973)

#### Completed

- [x] [bug: black bars and video crop on resizing Picture in Picture](https://github.com/crest-browser/Crest/issues/1467)

### [0.16](https://github.com/crest-browser/Crest/milestone/12)

#### Planned and in progress

- [ ] [feature: Restore reopened closed tabs to their previous position](https://github.com/crest-browser/Crest/issues/504)
- [ ] [feature: Share one extension install across chosen Spaces](https://github.com/crest-browser/Crest/issues/527)
- [ ] [feature: Deleting a pinned or saved tab can be undone](https://github.com/crest-browser/Crest/issues/612)
- [ ] [feature: Run extensions on WebKit pages on Mac via WKWebExtension](https://github.com/crest-browser/Crest/issues/682)
- [ ] [feature: Make Quick Window elegant and tiny when invoke like Little Arc.](https://github.com/crest-browser/Crest/issues/699)
- [ ] [feature: Horizontal Split Views](https://github.com/crest-browser/Crest/issues/1012)
- [ ] [feature: MCP tab organization and one-way handoff to user only Spaces](https://github.com/crest-browser/Crest/issues/1177)
- [ ] [feature:  In Window's Version, Add configurable Space Lock triggers and timeout options (idle timer, browser close, manual shortcut/button) instead of locking immediately on Space switch](https://github.com/crest-browser/Crest/issues/1750)
- [ ] [feature: MCP tab management tools (pin, save, move to folder, reorder)](https://github.com/crest-browser/Crest/issues/1989)

<!-- crest-roadmap-sync:end -->

These describe intended user outcomes rather than fixed implementation
promises. Scope may change when WebKit capability, accessibility, or physical
device evidence shows a better boundary.

## Release gates

Repeat these checks for each release candidate.

- Deploy and verify the production CloudKit schema.
- Complete two-device convergence testing for Space lifecycle, secure deletion, Keychain behavior, and offline edits.
- Exercise camera, microphone, document picker, picture-in-picture, and offline recovery on physical iPhone and iPad hardware.
- Finish physical accessibility coverage for VoiceOver, Voice Control, keyboard-only use, pointer interaction, larger text, reduced motion, and right-to-left localization.
- Validate Stage Manager and external-display behavior on iPad.
- Run the real-world migration corpus for bookmarks, tabs, folders, and portable archives from supported source browsers.

## Active platform work

- [Image-conversion compatibility](https://github.com/crest-browser/Crest/issues/163) is delivered. Slack Huddles remain deferred and are not claimed fixed or validated.

- Extension work is active in the Chromium Mac product. Preserve per-Space isolation, keep extensions out of private windows, and report what Crest's host does not support instead of presenting partially initialized extension UI as working.
- Validate default-browser registration and passkeys on physical devices before advertising passkey-provider support.
