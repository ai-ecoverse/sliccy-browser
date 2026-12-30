---
title: Chromium and WebKit on Mac
description: Choose the engine new pages open in, send a website to the other engine, and see what each engine supports.
slug: /engines
keywords: [engine, Chromium, WebKit, privacy, default engine, website rules, protected video, DRM, Widevine, FairPlay, third-party cookies]
---

import HelpVideo from '@site/src/components/HelpVideo';

# Chromium and WebKit on Mac

<HelpVideo id="0OeC1F92dkk" title="Walkthrough: Chromium and WebKit on Mac" />

Crest for Mac includes two web engines. New pages open in Chromium unless you choose otherwise, and any website or page can use WebKit, Apple's web engine. Crest on iPhone and iPad uses WebKit.

Your Spaces, tabs, history, passwords and settings are the same whichever engine shows a page. Website data is not: each engine keeps its own cookies and storage for a Space, so signing in to a site in Chromium does not sign you in to it in WebKit.

## Chromium

Crest's Chromium engine is Chromium with Crest's privacy changes. It sends Google none of your browsing, form or account data, and contacts Google only to keep certificate checks, download warnings and your extensions up to date. It runs [Chrome Web Store extensions](../extensions/install-chrome-web-store.md).

Chromium starts the first time you need it. If WebKit is your default and no page uses Chromium, it stays unloaded. Opening a Chromium page or an extension starts it, and it stays running until you quit Crest.

## Choose the default engine

1. Open **Crest Settings → Engines**.
2. Select **Chromium** or **WebKit**.

The default applies to pages you open afterwards. Open pages keep their engine, and links a page opens stay on that page's engine. After you choose an engine, select **Use Recommended** to return to Chromium.

## Open a website in the other engine

- **For one page:** choose **Page → Open Page in WebKit** or **Open Page in Chromium**. The page reloads in the other engine. Other pages from the site keep opening where they did.
- **For a whole website:** open Site Controls and change **Opens in**. The page reloads in that engine, and later pages from the website open there too.

A tab whose page runs in the engine that is not your default shows that engine's mark on its icon.

## Website rules

Choosing **Opens in** saves a website rule. Rules are listed under **Crest Settings → Engines → Website rules**, where you can:

- select **Add Website Rule…** to send a website to an engine before you visit it;
- select a rule to change its website or engine;
- select **Remove Rule** to return a website to your default engine.

Rules match the website's scheme, host and port. A rule for `example.com` does not cover its subdomains. A choice made while browsing privately is not saved as a rule; it lasts until you quit Crest.

## Protected video

Protected video plays in WebKit, with Apple's FairPlay. Netflix, Disney+, Max, Prime Video and JioHotstar open in WebKit unless you choose an engine for them.

When a page in Chromium asks for Widevine or PlayReady protected video, the page stays in Chromium and Crest offers **Open in WebKit**, which can play it with FairPlay. Some websites ask only to find out what your browser can play, so ignore the offer if nothing is missing. Crest offers it once for each website in a tab, and not for a website you have chosen an engine for. A video player the page embeds from another website makes no offer; choose **Page → Open Page in WebKit** instead.

Choosing **Open in WebKit** checks for unsaved work first, then saves a rule so the website opens in WebKit on later visits. Each engine keeps its own sign-ins, so you may need to sign in again there. Playback still depends on the site's support for FairPlay.

Earlier versions of Crest moved these pages to WebKit by themselves and saved a rule for the website. If a website still opens in WebKit and you didn't choose that, remove its rule under **Crest Settings → Engines → Website rules**.

## After updating from a WebKit-only Crest

Crest 0.6 and earlier used WebKit only. Updating from one of them keeps your Spaces, tabs, history and Crest Passwords. New pages open in Chromium unless you choose WebKit as your default. Each engine keeps separate website data, so Chromium does not inherit your WebKit sign-ins. Your existing WebKit website data remains available to pages opened in WebKit.

Extensions installed in earlier versions do not carry over. Install them again from the Chrome Web Store.

## What each engine supports

| Feature | Chromium | WebKit |
| --- | --- | --- |
| Chrome Web Store extensions | Yes | No |
| Reader | No | Yes |
| Built-in ad and tracker blocking | Yes | Yes |
| Protected video | No. Crest offers WebKit when a page asks for Widevine or PlayReady | FairPlay, when the website supports it |
| Third-party cookies | Allowed, except in private windows | Limited by WebKit's tracking prevention |
| Find in Page | Shows the number of matches | Shows whether there is a match |
| Save Web Archive | `.mhtml` file | `.webarchive` file |
| Inspect a page | Chromium DevTools | Web Inspector |

Tabs, Spaces, Split View, Peek, Crest Passwords, site permissions, Picture in Picture and downloads are available in both. Crest uses the same Picture in Picture player for video from both engines. Chromium downloads also offer pause and resume. See [Translate, read, and use page tools](./page-tools.md) and [Downloads](../privacy/history-archive-and-downloads.md#downloads) for details.

## Current Chromium limits

- Crest Passwords handles saved passwords. Built-in address and payment-card autofill are not available.
- Screen sharing offers your tabs in the same Space first, with their audio when the site asks for it. A window or your screen goes through the macOS picker, which shares no audio.
- Local service-worker and extension notifications work while Crest runs. Remote Web Push is not available.

See [Site permissions and notifications](../privacy/content-blocking-and-site-permissions.md) for permission controls and the Chromium engine's site and download protection limits.
