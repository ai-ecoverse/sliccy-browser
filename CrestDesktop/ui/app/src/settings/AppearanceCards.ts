import type { Component } from "svelte";

import type { Intent } from "@crest/contracts";

import type { Session } from "../Session";
import { RadioNavigation } from "./controls/RadioNavigation";

// #region Types

/** One card of an Appearance choice: its title, what it says of itself, whether it is chosen, and the intent it sends. */
export interface AppearanceCard {
    readonly title: string;
    /** What the choice does, in a few words, where the title leaves it open. */
    readonly note: string | null;
    readonly isChosen: boolean;
    readonly choosing: Intent;
}

// #endregion

/**
 * An Appearance choice drawn as one window preview for each option, the
 * chosen one marked, as the Mac's `CrestPreviewButton` rows on Settings ›
 * Appearance: the cards, the picture each draws, and the keys that move
 * among them. Each choice the core leaves to the platform is a subclass that
 * says what its cards are and draws their pictures.
 */
export abstract class AppearanceCards<Card extends AppearanceCard = AppearanceCard> {
    // #region Variables

    protected readonly session: Session;

    // #endregion

    // #region Constructors

    protected constructor(session: Session) {
        this.session = session;
    }

    // #endregion

    // #region Abstract Methods

    /** The picture a card draws. */
    public abstract readonly picture: Component<{ card: Card }>;

    /** The cards, in the order of the choice's options. */
    public abstract get cards(): readonly Card[];

    // #endregion

    // #region Actions - Choosing

    /** Chooses `card`'s option. */
    public choose(card: Card): void {
        void this.session.core.send(card.choosing).catch(() => undefined);
    }

    /** Whether the card at `index` takes Tab, which the chosen card does, or the first while none is. */
    public takesTab(index: number): boolean {
        const chosen = this.cards.findIndex((card) => card.isChosen);
        return index === chosen || (chosen < 0 && index === 0);
    }

    /** The arrow keys on the card at `index`, which choose and focus the next or previous card, as a radio group's do. */
    public keys(index: number): (event: KeyboardEvent & { currentTarget: HTMLElement }) => void {
        const choices = this.cards.map((card) => ({ value: card }));
        return RadioNavigation.handler(choices, index, (card) => this.choose(card));
    }

    // #endregion
}
