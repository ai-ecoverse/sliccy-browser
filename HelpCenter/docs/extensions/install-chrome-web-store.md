---
title: Install from the Chrome Web Store
description: Add an extension from its Chrome Web Store page to the current Crest Space.
slug: /install-chrome-web-store
sidebar_label: Chrome Web Store
sidebar_position: 1
keywords: [Chrome Web Store, Add to Crest, CRX3, install extension, Space]
---

import HelpVideo from '@site/src/components/HelpVideo';

# Install from the Chrome Web Store

<HelpVideo id="0iM822Lstw4" title="Walkthrough: Install from the Chrome Web Store" />

Crest for Mac installs extensions from the Chrome Web Store. Extensions run on Chromium pages. Pages you open in WebKit, and Crest on iPhone and iPad, run no extensions.

## Before you add it

Switch to the Space that should own the extension. Its package, enablement, permissions, storage and pinning stay separate from every other Space and device, except the other Spaces of its [Sub-Space](../spaces/sub-spaces.md) group, which share it.

## Install the extension

1. In a normal Crest window on Mac, open the extension's page in the **Chrome Web Store**.
2. Select the store's own button, which reads **Add to Crest**. You can also open **Site Controls** and select **Install Extension…**.
3. Wait while Crest downloads the package from Google's update service. Chromium checks the publisher's signature and the extension's ID before the review appears.
4. In the review sheet, check the extension's name and the **Verified Chrome Web Store package** label.
5. Read the permission warnings under **Review Access and Compatibility**, which opens expanded. Where the extension allows it, turn on **Withhold website access until I grant it**.
6. To install the same package in more Spaces, select **Install in other Spaces…** and choose them. A Sub-Space group appears once, as its primary Space, and the current Space's own group isn't listed, because its Spaces already share the extension.
7. Select **Add Extension**, then **Done**.

Once installed, the listing's button reads **Added to Crest**, and it offers **Remove from Crest** for this Space.

## Use it after installation

- The extension starts out pinned to the strip below the address field in each Space you installed it in. To reach it from **Site Controls → Extensions** instead, choose **Unpin from Toolbar** from its menu. See [Pin extensions and use popups](./pin-and-use-popups.md).
- Open **Crest Settings → Spaces**, click the gear on the Space's card, then select **Extensions**. Expand the extension to turn it on or off, open its settings, manage its permissions, copy it to other Spaces, or remove it.
- If the extension has keyboard commands, see [Set extension keyboard shortcuts](./keyboard-shortcuts.md).

## Updates

Chromium updates Chrome Web Store extensions on its own and checks each update's signature and permissions.

## When you can't install

- Private windows keep the store's own behavior and do not offer **Add to Crest**.
- A locked Space, or one that has been deleted, cannot receive an extension or a copy.
- Apart from unpacked extensions in developer mode, Crest installs extensions from the Chrome Web Store. If an extension is made for another browser, look for its Chrome Web Store version.

Next: [Manage permissions and website access](./manage-permissions-site-access.md).
