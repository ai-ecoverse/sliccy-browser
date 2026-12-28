import { type DeviceLayout, EditDeviceLayout, type LayoutEdit, type LayoutProblem } from "@crest/contracts";

import { FrameAnswer } from "../../../core/FrameAnswer.svelte";
import type { CoreConnection } from "../../../Session";
import type { LayoutEditorFacts } from "./LayoutEditorFacts.svelte";

/**
 * The layout as an edit the person has yet to let go of would leave it, which
 * the core makes and the editor draws, as the Mac's session drafts one while
 * a piece is carried or sized. The edit is sent only as it is let go.
 */
export class LayoutDraft {
    // #region Variables

    private readonly facts: LayoutEditorFacts;
    private readonly answer: FrameAnswer<EditDeviceLayout>;
    private layout: DeviceLayout | null = null;
    private proposed = $state.raw<LayoutEdit | null>(null);

    /** The layout with the edit made, or null while there is none, or the core refuses it. */
    public get candidate(): DeviceLayout | null {
        const { current } = this.answer;
        return this.proposed && current && !current.problem ? current.layout : null;
    }

    /** The rule the edit breaks, or null. */
    public get problem(): LayoutProblem | null {
        return this.proposed ? (this.answer.current?.problem ?? null) : null;
    }

    // #endregion

    // #region Constructors

    public constructor(session: CoreConnection, facts: LayoutEditorFacts) {
        this.facts = facts;
        this.answer = new FrameAnswer(session, () => this.question());
        $effect(() => () => this.answer.end());
    }

    // #endregion

    // #region Actions - Drafting

    /** Drafts `edit` made to `layout`, or nothing where it is null. */
    public propose(layout: DeviceLayout, edit: LayoutEdit | null): void {
        this.layout = layout;
        this.proposed = edit;
        this.answer.ask();
    }

    /** The edit last proposed once the core has kept it, or null where it breaks a rule. */
    public async settled(): Promise<LayoutEdit | null> {
        const { proposed } = this;
        if (!proposed) return null;
        const edited = await this.answer.final();
        return edited && !edited.problem ? proposed : null;
    }

    /** Lets the draft go, so the layout draws as it stands. */
    public clear(): void {
        this.proposed = null;
        this.answer.end();
    }

    private question(): EditDeviceLayout | null {
        const { layout, proposed } = this;
        return layout && proposed && EditDeviceLayout({ layout, edit: proposed, facts: this.facts.edit });
    }

    // #endregion
}
