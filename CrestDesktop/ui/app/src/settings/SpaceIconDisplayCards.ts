import { ChooseSpaceIconDisplay, SpaceIconDisplay } from "@crest/contracts";

import type { Session } from "../Session";
import { type AppearanceCard, AppearanceCards } from "./AppearanceCards";
import SpaceIconPicture from "./SpaceIconPicture.svelte";

// #region Types

/** One way the Space switcher shows Spaces: as icons, or as dots. */
export interface SpaceIconCard extends AppearanceCard {
    readonly showsDots: boolean;
}

// #endregion

/** How the Space switcher shows Spaces, as the Mac's `BrowserSpaceIconsAppearanceGroup` draws its cards. */
export class SpaceIconDisplayCards extends AppearanceCards<SpaceIconCard> {
    // #region Static Variables

    /** The sample tabs above the switcher, each with its emoji: Windows' own art, as the Mac's previews draw theirs. */
    public static readonly sampleTabs: readonly (readonly [string, string])[] = [
        ["📄", "Launch notes"],
        ["🧠", "Decision log"],
        ["✅", "Launch checklist"],
    ];

    /** The switcher's Spaces as dots. */
    public static readonly sampleDots = "●　●　●　●";

    // #endregion

    // #region Variables

    public readonly picture = SpaceIconPicture;

    /** One card for each way, the one the switcher shows now chosen. */
    public get cards(): readonly SpaceIconCard[] {
        const shown = this.session.appearance.current.shownSpaceIcons;
        return SpaceIconDisplay.all.map((display) => ({
            title: display.title,
            note: null,
            isChosen: display === shown,
            showsDots: display.showsDots,
            choosing: ChooseSpaceIconDisplay({ display }),
        }));
    }

    // #endregion

    // #region Constructors

    public constructor(session: Session) {
        super(session);
    }

    // #endregion
}
