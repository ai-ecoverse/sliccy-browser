import {
    ApplyLayoutPreset,
    type DeviceLayout,
    LayoutPreset,
    type LayoutPresetOffer,
    OfferLayoutPresets,
} from "@crest/contracts";

import type { Session } from "../Session";
import { type AppearanceCard, AppearanceCards } from "./AppearanceCards";
import type { LookAndFeelPreview } from "./LookAndFeelPreview.svelte";
import WindowLayoutPicture from "./WindowLayoutPicture.svelte";

// #region Types

/** One layout the window starts from, as this device would wear it, or no layout before the core has said. */
export interface WindowLayoutCard extends AppearanceCard {
    readonly layout: DeviceLayout | null;
    /** The Space whose colors the picture wears. */
    readonly preview: LookAndFeelPreview;
}

// #endregion

/** The layouts the window starts from, as the Mac's layout editor offers its presets (`BrowserLayoutEditorPresetButton`). */
export class WindowLayoutCards extends AppearanceCards<WindowLayoutCard> {
    // #region Variables

    public readonly picture = WindowLayoutPicture;

    private readonly preview: LookAndFeelPreview;

    /** Each preset as this device would wear it, or none before the core has said. */
    private offers = $state.raw<readonly LayoutPresetOffer[]>([]);
    private asked = 0;

    /** One card for each preset, the one the window's layout matches chosen. */
    public get cards(): readonly WindowLayoutCard[] {
        const expectedRevision = this.session.state.deviceLayout?.revision ?? 0n;
        return LayoutPreset.all.map((preset) => {
            const offer = this.offers.find((candidate) => candidate.preset === preset);
            return {
                title: preset.title,
                note: preset.note,
                isChosen: offer?.isCurrent ?? false,
                layout: offer?.layout ?? null,
                preview: this.preview,
                choosing: ApplyLayoutPreset({ preset, expectedRevision }),
            };
        });
    }

    // #endregion

    // #region Constructors

    /** The layouts of this device, drawn in the colors of the Space `preview` shows. */
    public constructor(session: Session, preview: LookAndFeelPreview) {
        super(session);
        this.preview = preview;
        $effect(() => this.ask(session.state.deviceLayout, session.appearance.current.sidebarOnRight));
    }

    // #endregion

    // #region Actions - Asking

    /**
     * Asks for the presets again as the layout or its side changes, which is
     * all they depend on. Each answer names its pieces anew, so it isn't one
     * the core can say when to ask for (`CoreAnswer`).
     */
    private ask(_layout: DeviceLayout | null, _sidebarOnRight: boolean): void {
        const request = ++this.asked;
        void this.session.core.query(OfferLayoutPresets()).then(
            (answer) => {
                if (request === this.asked) this.offers = answer.presets;
            },
            () => undefined,
        );
    }

    // #endregion
}
