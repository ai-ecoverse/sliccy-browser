import {
    EditedLook,
    LookPaint,
    type SpaceBranding,
    SpaceHouse,
    type SpaceLookEdit,
    type SpacePaint,
    SpaceWell,
} from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { Session } from "../../Session";
import type { SetupSpace } from "../../setup/SetupSpaceDraft.svelte";
import { LookEditor } from "./LookEditor.svelte";
import { PacedSend } from "./PacedSend.svelte";
import { SpaceWellFill } from "./SpaceWellFill";

/**
 * The look of a Space Setup will make, as the Mac's BrowserSetupSpacePage
 * edits it: a draft, not yet a Space, so the core makes each edit to the
 * draft's look as a question (`EditedLook`) and draws it (`LookPaint`), and
 * the page revises the draft with what it answers, as it revises the rest of
 * the draft. A drag's edits are asked at most once a frame, one at a time.
 * Construct it while a component initializes.
 */
export class SetupLookEditor extends LookEditor {
    // #region Variables

    /** The Background and Accent wells the page shows. */
    public readonly wells: readonly SpaceWellFill[];

    private readonly setup: { readonly current: SetupSpace };
    private readonly painted: CoreAnswer<LookPaint>;
    private readonly edits: PacedSend<SpaceLookEdit>;

    /** The draft's look, or Crest's own while the page has no draft to show, when it draws nothing of it. */
    public get look(): SpaceBranding {
        return this.setup.current.customization?.branding ?? SpaceHouse.crest.look;
    }

    public get paint(): SpacePaint | null {
        return this.painted.current;
    }

    public get isSettled(): boolean {
        return this.edits.isSettled;
    }

    // #endregion

    // #region Constructors

    /** The look of the draft Space `setup` follows, whose edits `session`'s core makes. */
    public constructor(session: Session, setup: { readonly current: SetupSpace }) {
        super(session);
        this.setup = setup;
        this.painted = new CoreAnswer(session, () => LookPaint({ look: this.look }));
        this.edits = new PacedSend((edit) => this.revise(edit));
        this.wells = [
            new SpaceWellFill(this, SpaceWell.background, true),
            new SpaceWellFill(this, SpaceWell.accent, false),
        ];
    }

    // #endregion

    // #region Actions - Editing

    public edit(edit: SpaceLookEdit): void {
        void this.revise(edit);
    }

    public editDragging(edit: SpaceLookEdit, control: object): void {
        this.edits.push(edit, control);
    }

    public dragTexture(textureStrength: number): void {
        this.setup.current.customize((current) => ({
            ...current,
            branding: { ...current.branding, textureStrength, hasCustomAppearance: true },
        }));
    }

    /** Revises the draft with its look as the core makes `edit` to it. */
    private async revise(lookEdit: SpaceLookEdit): Promise<void> {
        try {
            const branding = await this.core.query(EditedLook({ look: this.look, lookEdit }));
            this.setup.current.customize((current) => ({ ...current, branding }));
        } catch {
            // An edit the core refuses leaves the draft as it is.
        }
    }

    // #endregion
}
