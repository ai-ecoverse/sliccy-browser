import {
    type AddressLines,
    type BrowserCommand,
    SidebarLabel,
    type SidebarList,
    type SpaceState,
    TabPlacement,
    type TabState,
} from "@crest/contracts";

import type { Session } from "../../../Session";
import { type ActionPresentation, ExtensionActions } from "../../ExtensionActions";
import type { LayoutPieces } from "../LayoutPieces.svelte";

/**
 * What the editor's pieces show of the window: the shown Space's own pins,
 * tabs, extensions and address, so a layout is arranged with what it will
 * hold, as the Mac's editor draws each piece in its place. A locked Space shows
 * none of its tabs, extensions or address until it's unlocked.
 */
export class LayoutFaceContents {
    // #region Variables

    private readonly pieces: LayoutPieces;
    private readonly actions: ExtensionActions;

    public get session(): Session {
        return this.pieces.session;
    }

    public get space(): SpaceState {
        return this.pieces.space;
    }

    public get spaces(): readonly SpaceState[] {
        return this.pieces.projection.spaces;
    }

    public get shownTabId(): string | null {
        return this.pieces.projection.shownTabId;
    }

    /** The shown Space's pinned tabs. */
    public readonly pins: readonly TabState[] = $derived.by(() => (this.isLocked ? [] : this.pinsOf(this.space)));

    /** The shown Space's tabs below its pins, folders' own left in them. */
    public readonly tabs: readonly TabState[] = $derived.by(() => {
        const { isLocked, space } = this;
        if (isLocked) return [];
        return space.sidebar.lists
            .filter((list) => list.section !== TabPlacement.pinned && list.folderId === null)
            .flatMap((list) => LayoutFaceContents.tabsIn(list, space));
    });

    public get extensions(): readonly ActionPresentation[] {
        return this.isLocked ? [] : this.actions.pinnedHere;
    }

    /** How many extensions the shown Space pins, whose room stands while a lock keeps them out of sight. */
    public get extensionCount(): number {
        return this.actions.pinnedHere.length;
    }

    /** The shown page's address, as its field draws it. */
    public get address(): AddressLines | null {
        if (this.isLocked) return null;
        return this.pieces.page?.live.displayAddress ?? this.pieces.shownTab?.displayAddress ?? null;
    }

    /** Whether the shown Space must be unlocked before it shows what it holds. */
    private get isLocked(): boolean {
        return this.pieces.projection.shownSpaceLocked;
    }

    /** What the field says while there is none. */
    public readonly addressPrompt = SidebarLabel.addressPrompt.text;

    // #endregion

    // #region Constructors

    /** Shows what the pieces of `pieces`' window hold. */
    public constructor(pieces: LayoutPieces) {
        this.pieces = pieces;
        this.actions = new ExtensionActions(pieces.session, {
            get spaceId() {
                return pieces.space.id;
            },
            get profileId() {
                return pieces.space.profileId;
            },
            get pageId() {
                return pieces.page?.id ?? null;
            },
            get pageKey() {
                return pieces.extensionPageKey;
            },
        });
    }

    // #endregion

    // #region Actions - Reading

    /** The pinned tabs of `space`. */
    public pinsOf(space: SpaceState): readonly TabState[] {
        return space.sidebar.lists
            .filter((list) => list.section === TabPlacement.pinned)
            .flatMap((list) => LayoutFaceContents.tabsIn(list, space));
    }

    /** The live page `tab` has in this window, if any. */
    public pageOf(tab: TabState): string | null {
        return this.pieces.projection.pagesByTab.get(tab.id) ?? null;
    }

    /** The symbol a button of `command` draws. */
    public symbol(command: BrowserCommand): string {
        return this.pieces.symbol(command);
    }

    private static tabsIn(list: SidebarList, space: SpaceState): readonly TabState[] {
        return list.rows.flatMap((row) => {
            const ids = row.members.length > 0 ? row.members : [row.id];
            return ids.flatMap((id) => space.tabs.find((tab) => tab.id === id) ?? []);
        });
    }

    // #endregion
}
