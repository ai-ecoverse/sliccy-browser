---
title: Turn Crest Passwords on or off per Space
description: Control Crest-owned password suggestions, generation, and save prompts independently for every Space.
slug: /crest-passwords-per-space
sidebar_label: Crest Passwords
sidebar_position: 6
keywords: [Crest Passwords, password settings, Space, Keychain, turn off]
---

import HelpVideo from '@site/src/components/HelpVideo';

# Turn Crest Passwords on or off per Space

<HelpVideo id="3-nFo84s8N8" title="Walkthrough: Turn Crest Passwords on or off per Space" />

Crest Passwords are private to the Space that owns them. You can stop using Crest-owned suggestions, generation, and save prompts in one Space without deleting its saved passwords or changing another Space. The Spaces of a [Sub-Space](./sub-spaces.md) group share one set of passwords and these settings.

## Change the setting

On Mac:

1. Open **Crest Settings** and select **Autofill**.
2. With **Passwords** chosen under **Show**, choose the Space you want to change from the **Space** menu. The menu lists each Space of a Sub-Space group on its own, but they all show the group's one set.
3. Turn **Use Crest Passwords** on or off.

On iPhone and iPad:

1. Open **Settings → Autofill**.
2. Choose the Space you want to change from the **Space** menu.
3. Turn **Use Crest Passwords** on or off.

When Crest Passwords is off, saved passwords remain in that Space until you delete them. Turning the setting back on makes them available to matching sites again.

## Related controls

On Mac, the same page lists the Space’s saved passwords. The **…** menu above them holds **Import Passwords…**, **Export Passwords…**, **Import from Another Browser…** and **Select**, which lets you choose passwords to export or delete together. On iPhone and iPad, **Manage Saved Passwords…** opens the list, with the same kind of **…** menu. When Crest Passwords is on, the page can also show:

- **Sync with iCloud Keychain**, which updates whether existing and future Crest credentials in that Space synchronize through the system Keychain.
- **Offer a copy to Passwords**, which lets the system Passwords app ask separately for a copy after Crest saves in the Space. It appears only where the system allows Crest to offer copies.

System Passwords and passkeys are provider-managed and may appear in any Space for a matching site. They are separate from Crest Passwords’ Space-local records. The page's **System passkeys** section shows whether websites in Crest can use them; while it reads **Awaiting Apple approval**, this build of Crest can't ask for that access yet. On Mac, check Crest’s access to system passkeys in **Settings → Privacy → System permissions → Passkeys**.

:::info What turning it off does not do
It does not delete saved passwords, export them, move them to another Space, or place password values in CloudKit session data.
:::

A locked Space must be unlocked before Crest reveals its account and site metadata or changes its password settings.
