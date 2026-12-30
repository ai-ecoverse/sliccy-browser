---
title: History, Archive, downloads, and retention
description: Search, restore, remove, and retain browser records independently in each Space.
slug: /history-archive-and-downloads
keywords: [Library, history, Archive, downloads, filters, clear, retention, restore, cleanup]
---

import HelpVideo from '@site/src/components/HelpVideo';

# History, Archive, downloads, and retention

<HelpVideo id="OftPiUXa0N4" title="Walkthrough: History, Archive, downloads, and retention" />

History, Archive, and Downloads are common browser surfaces, but every record remains attached to the Space that created it. The Spaces of a [Sub-Space](../spaces/sub-spaces.md) group share one history.

## The Library

The Library brings a Space's history, archived tabs and downloads together on one timeline. On Mac, click the Library button at the foot of the sidebar and the sidebar turns into the Space's Library; right-click the button to open History, Archive or Downloads directly. On iPad, the Library button turns the sidebar into the Library, and on iPhone it opens the Library as a sheet; touch and hold it to open one list directly.

Search the Space's records from the field at the top, and switch between **All**, **History**, **Archive** and **Downloads** under it. **Filters** narrow the list by website, date, title and more, and you can combine them, each including or excluding what it matches. **Clear** removes just the records the view lists after your search and filters, once you confirm; downloaded files stay on disk.

## History

Press **Command-Y**, or choose **Show History** from the menu or the command palette, to open the Library on History. Search visits in the current Space and click one to open it in a new tab. The command palette also includes relevant history matches while you type.

## Archive

Archive contains manually closed or archived tabs, automatic Space cleanup, tabs closed by sync, and expired Quick Windows. Filter by **Archive Reason** when you know how the item left the sidebar. Click an archived tab to restore it to an appropriate live position in that Space. **Reopen Closed Tab** in the Space's ••• menu brings back the last one without opening the Library, and on iPhone and iPad, touching and holding New Tab lists the last five. When a sync closed tabs you meant to keep, right-click one of them, or touch and hold it, to restore every tab that sync closed in the Space.

On iPhone and iPad, a tab card's picture of its page is saved on the device only while the tab is open. Closing the tab deletes it, and the Archive keeps the address and title without it.

Use **Shift-Command-E** on Mac, or **Command-E** on iPad, to archive the current tab, **Shift-Command-T** to reopen the last closed tab, and **Shift-Command-K** to clear your other open tabs into Archive, keeping the one you’re on and the rest of its Split View. **Option-Shift-Command-K** clears every open tab, the one you’re on included. Pinned and saved tabs stay either way. **Show Archive** has no default shortcut; assign one in **Settings → Shortcuts** on Mac.

## Downloads

Open Downloads with **Shift-Command-J**. Crest tracks status, destination, failures, and blocked automatic downloads. On Mac, new downloads also pile up on the Library button until you look at them: click the top file to open it, or drag it to a folder, a page or another app. Each Space chooses its download folder, and whether to ask where to save each download, on the Browsing tab of its page in Settings on Mac. Removing or expiring a download record does not delete the downloaded file from disk.

Chromium downloads offer **Pause Download** while transferring and **Resume Download** when the engine can continue a paused or interrupted transfer. Depending on the server, resuming may restart the file. The same download record keeps its chosen destination. Cancel ends the transfer; removing a failed record does not retry it. WebKit downloads do not offer these pause and resume controls.

An unsafe-file warning requires its own decision. Resuming a transfer does not approve a warning or bypass a block. See [Malicious sites and downloads](./content-blocking-and-site-permissions.md#malicious-sites-and-downloads) for the limits of Chromium's Google-free protection.

## Retention per Space

On Mac, open **Settings → Privacy** and choose the Space under **Spaces**; its page opens on the Privacy tab. On iPhone and iPad, open **Settings → Privacy & Permissions** and choose the Space from the **Space** menu. Choose **1 Day, 1 Week, 30 Days, 90 Days, 1 Year, or Forever** independently for History, Archived Tabs, and Download Records. The Spaces of a [Sub-Space](../spaces/sub-spaces.md) group share these choices.

Crest checks retention when it opens, after sync, and every 15 minutes while active. Shortening a duration can permanently remove older synchronized records, so Crest confirms the destructive change first.

Current-tab automatic cleanup is a different setting, **Archive current tabs** on the Browsing tab of the Space's page on Mac. It archives old unpinned tabs after the chosen interval, keeping them recoverable until the Archive retention policy later expires them.
