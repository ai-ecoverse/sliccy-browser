---
title: Organize tabs, saved pages, and folders
description: Use current tabs, pinned sites, saved locations, folders, Archive, and Keep Loaded deliberately.
slug: /organize-tabs-and-folders
keywords: [tabs, cards, grid, stack, deck, pinned, saved, favorites, folders, Archive, Keep Loaded]
---

import HelpVideo from '@site/src/components/HelpVideo';

# Organize tabs, saved pages, and folders

<HelpVideo id="x9Qc7UJy7LQ" title="Walkthrough: Organize tabs, saved pages, and folders" />

Crest uses a few distinct kinds of tab so temporary work and lasting structure do not become the same pile.

## Current tabs

An ordinary page appears in the current-tabs area. Close or archive it when finished, or let the Space’s cleanup policy move old unpinned tabs into Archive.

## Show open tabs as cards on iPhone and iPad

Open tabs can show as a list or as cards with a picture of each page. Choose under **Open Tabs** in **Settings → Appearance**; each device keeps its own choice.

- **Rows** lists tabs by name.
- **Grid** stands cards side by side, as many as fit.
- **Stack** lays cards over one another, so you see the top of each page. Swipe a tab’s card left to close the tab. To change Spaces with a left swipe, start it outside the tabs’ cards.
- **Deck** shows one large card at a time. Swipe sideways over it for the next. Scroll down past your saved tabs to reach it, or tap the Space’s name to collapse them. Swipe a tab’s card up to close the tab.

Tap a card to open its tab. A folder is one card: tap it to open the folder over the list, and tap outside it to close it. In Stack and Deck, the swipe that closes a tab works in an open folder too. A Split View is one card too, and tapping it opens the split.

Touch and hold a card, then drag it. The others make room for it, and holding it near the top or bottom scrolls the list. Over the middle of another card, the top half makes a folder of the two, and the bottom half puts them side by side in a Split View. Drag a card out of an open folder to take the tab out of it. To save a tab, drag its card up among the saved tabs. While saved tabs are closed, drag it to the Space’s name, which becomes a place to drop it.

## Pinned sites

Pinned sites appear as a compact icon grid near the top of a Space. Use them for always-close destinations such as mail, calendar, or a dashboard. Choose **Pin or Unpin Current Tab** or press **Command-D**. You can also right-click a tab and choose **Pin Tab**, or right-click a pinned tab and choose **Unpin Tab**; on iPhone and iPad, touch and hold the tab instead.

## Saved tabs and saved locations

A saved tab belongs to the durable sidebar, optionally inside a folder. Its saved location is a home URL: you can navigate away, then double-click the saved-location indicator or use the context menu to return home. The context menu can replace or reset that saved location.

## Folders

Folders work in both Saved and Current Tabs. Rename them, choose a color or symbol, collapse them, nest them, and reorder their contents. Drag a complete folder between the two sections to move its tabs and nested folders together. You can also use the folder menu to change sections.

Both kinds restore and sync with their section. Moving a folder preserves its name, color, hierarchy, and contents. Drag a tab onto another current tab to create a folder, or use its context menu to create or choose a folder.

When an extension groups tabs, as Claude does with the tabs it works in, the group appears as a current folder with the group's name and color. Editing that folder changes the group the extension sees. See [Extension compatibility](../extensions/api-compatibility-matrix.md).

Drop along a folder’s top or bottom edge to place a tab beside it, including between empty folders. Drop inside the folder to file the tab.

## Context-menu actions

Right-click on Mac or touch and hold on iPhone and iPad. Depending on the item, Crest offers rename, copy link, change icon, pin, save, move to Space, add to Split View, duplicate, unload, Keep Loaded, close, archive, reset saved location, or delete.

## Organize several items at once

Select tabs, Split View groups, and folders together to organize them in one step. On Mac, **Command-click** toggles individual items and **Shift-click** selects a range. Use the selected items’ context menu for the available batch actions, or drag the selection to its destination.

On iPhone and iPad, open the Space’s ••• menu and choose **Select Tabs**, or touch and hold a tab, a split or a folder and choose **Select**. Every row then shows a circle:

- Tap a row to pick it, or slide down the circles to pick several in a row. A split counts as one row.
- Tap a folder’s icon, or a group’s name, to open or close it. The rest of its row picks the folder with everything in it.
- Use **All** at the top to pick every open tab, and **None** to let go of them.
- Use the bar at the bottom to **Save**, **Group**, **Move** or **Archive** what you picked. **More** has the rest, such as copying links and pinning.
- Drag any picked row to move them all.

Tap **Done** when you’re finished. Opening a page or the Library, or switching Spaces, ends it too.

A selected folder carries its nested contents with it. Archiving or moving it to another Space takes the folder along with its tabs, while pinning and copying links act on the tabs inside it. VoiceOver exposes selection actions too.

## Clear open tabs

Use **Clear** on the sidebar divider to archive your open tabs except the one you’re on and, when it’s in a Split View, the tabs beside it. Pinned and saved tabs stay. On Mac, hold Option to turn it into **Clear All**, which archives every open tab, the one you’re on included. Both are also in the Tabs menu, the command palette and the Space’s ••• menu as **Clear Other Tabs** and **Clear All Tabs**; on iPhone and iPad, Clear All Tabs is in that ••• menu. Cleared tabs remain recoverable in Archive, subject to the Space’s retention settings.

Clearing tabs, archiving a group’s tabs and archiving the tabs or folders you selected all show a notice with **Undo**, which puts the tabs back where they were, in their folder, group and Split View. On Mac, **Edit → Undo** does the same after the notice has gone.

## Reopen a closed tab

Choose **Reopen Closed Tab** in the Space’s ••• menu to bring back the last tab you closed there. On iPhone and iPad, you can also touch and hold the New Tab button to choose from the last five, or choose **Show Archive** there for the rest.

## Keep Loaded and unload

**Keep Loaded** protects an important live page from ordinary unloading. It is useful for an unsaved editor, a live call, or a dashboard whose in-page state matters. Crest can still respond to genuine system memory pressure.

Choose **Unload** when you want to release a page but retain its tab. On Mac, middle-clicking a current tab closes it; middle-clicking a pinned or saved item unloads its page while keeping the durable item.
