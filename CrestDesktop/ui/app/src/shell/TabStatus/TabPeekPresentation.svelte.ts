import { untrack } from "svelte";

import type { Session } from "../../Session";
import type { Peek } from "../WindowPeek.svelte";
import { TabPeekArrangement } from "./TabPeekArrangement";
import { TabPeekMotion } from "./TabPeekMotion";
import type { TabStatusPresentation } from "./TabStatusPresentation.svelte";

// #region Types

/** The tab whose icon shows its Peek, read as it stands now. */
export interface TabPeekInput {
    readonly session: Session;
    readonly status: TabStatusPresentation;
}

// #endregion

/**
 * The Peek a tab shows on its icon, from the moment it opens until its site's
 * icon has gone back behind the tab's own. A row drawn anew while its Peek is
 * open shows it at rest. Make it during the view's initialization.
 */
export class TabPeekPresentation {
    // #region Variables

    private readonly input: TabPeekInput;
    /** Whether the Peek was open before the row was drawn. */
    private wasOpen: boolean;
    private motion: TabPeekMotion | null = null;
    private own: HTMLElement | null = null;

    /** The Peek whose site's icon the tab shows: an open one, or one whose icon is still leaving. */
    public shown = $state.raw<Peek | null>(null);

    /** How the two icons stand together, as the person chose for statuses. */
    public get arrangement(): TabPeekArrangement {
        return this.input.session.appearance.current.tabs.statusStyle.replacesIcon
            ? TabPeekArrangement.replacing
            : TabPeekArrangement.cards;
    }

    // #endregion

    // #region Constructors

    /** Follows `input`'s tab for the lifetime of its row or tile. */
    public constructor(input: TabPeekInput) {
        this.input = input;
        this.shown = untrack(() => input.status.peek);
        this.wasOpen = this.shown !== null;
        $effect(() => this.follow(input.status.peek, this.arrangement));
    }

    // #endregion

    // #region Actions - Drawing

    /** Keeps `element`, which holds the tab's own icon. */
    public holdOwn(element: HTMLElement): void {
        this.own = element;
    }

    /** Brings the peeked site's icon in as its `card` is drawn, until the answer is called. */
    public bringIn(card: HTMLElement): () => void {
        return untrack(() => {
            if (this.own) this.motion = this.setOff(this.own, card);
            return (): void => {
                this.motion?.stop();
                this.motion = null;
            };
        });
    }

    private setOff(own: HTMLElement, card: HTMLElement): TabPeekMotion {
        const motion = new TabPeekMotion(this.input.session.appearance, own, card);
        if (this.wasOpen) motion.rest(this.arrangement);
        else motion.open(this.arrangement);
        this.wasOpen = false;
        return motion;
    }

    // #endregion

    // #region Actions - Following

    private follow(peek: Peek | null, arrangement: TabPeekArrangement): void {
        if (peek) {
            this.shown = peek;
            this.motion?.open(arrangement);
            return;
        }
        const gone = (): void => {
            this.shown = null;
        };
        if (this.motion) this.motion.close(arrangement, gone);
        else gone();
    }

    // #endregion
}
