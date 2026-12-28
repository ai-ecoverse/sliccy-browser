import {
    type CrestPart,
    type CrestPartTile,
    CrestStudioStep,
    LookChoices,
    SpaceIconStyle,
    type SpaceLookEdit,
} from "@crest/contracts";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { CoreConnection } from "../../Session";
import type { Choice } from "../controls";
import type { SpaceAppearanceModel } from "../SpaceAppearance/SpaceAppearanceModel.svelte";

/**
 * The Crest section under More Customization, as the Mac's BrowserCrestForge
 * steps through a crest: the core's steps (`CrestStudioStep.all`), the one
 * chosen, which the page keeps as it moves between Spaces, as the Mac's
 * `forgeStep` does, and that step's galleries as the core paints them
 * (`LookChoices`), each tile with the edit that wears it. The galleries are of
 * the editor's gallery look, so they hold still while a drag runs and are asked
 * for once an edit is finished, before the section shows too, so it opens
 * whole. A step takes the place of the one before it once its galleries are in.
 */
export class CrestStudioModel {
    // #region Static Variables

    /** BrowserCrestForgeMetrics.tileCrestSize. */
    public static readonly tileCrest = 56;

    /** The step every Appearance page opens on: the one last shown, which outlives a page. */
    private static remembered: CrestStudioStep = CrestStudioStep.shape;

    // #endregion

    // #region Variables

    /** The steps, for the step bar. */
    public readonly steps: readonly Choice<CrestStudioStep>[] = CrestStudioStep.all.map((step) => ({
        value: step,
        label: step.title,
    }));

    private readonly editor: SpaceAppearanceModel;
    private readonly painted: CoreAnswer<LookChoices>;
    private chosen = $state.raw<CrestStudioStep>(CrestStudioModel.remembered);

    /** The step chosen in the step bar. */
    public get step(): CrestStudioStep {
        return this.chosen;
    }

    /** Whether the galleries in are the Emblem step's, which its own controls show. */
    public get showsEmblem(): boolean {
        return this.painted.answeredQuestion?.step === CrestStudioStep.emblem;
    }

    /** The tiles of the step shown, or none before the core has painted the first. */
    public get tiles(): readonly CrestPartTile[] {
        return this.painted.current?.galleries.flatMap((gallery) => gallery.tiles) ?? [];
    }

    // #endregion

    // #region Constructors

    /** The studio of `editor`'s crest, whose galleries `connection`'s core paints. Construct it while a component initializes. */
    public constructor(connection: CoreConnection, editor: SpaceAppearanceModel) {
        this.editor = editor;
        this.painted = new CoreAnswer(connection, () => {
            const look = editor.galleryLook;
            return look.iconStyle === SpaceIconStyle.layeredCrest ? LookChoices({ look, step: this.chosen }) : null;
        });
    }

    // #endregion

    // #region Actions - Steps

    /** Shows `step`, which later pages open on. */
    public open(step: CrestStudioStep): void {
        CrestStudioModel.remembered = step;
        this.chosen = step;
    }

    // #endregion

    // #region Actions - Galleries

    /** The tiles of `part`'s gallery, or none where the step shown has none of it. */
    public tilesOf(part: CrestPart): readonly CrestPartTile[] {
        return this.painted.current?.galleries.find((gallery) => gallery.part === part)?.tiles ?? [];
    }

    /** Makes a tile's `edit` to the Space's look. */
    public choose(edit: SpaceLookEdit): void {
        this.editor.edit(edit);
    }

    // #endregion
}
