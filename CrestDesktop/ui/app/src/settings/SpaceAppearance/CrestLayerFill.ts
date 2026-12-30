import {
    type ColorFill,
    type CrestLayer,
    CrestLayerFillEdit,
    type CrestLayerPaint,
    type CrestStudioStep,
    type DrawnFill,
} from "@crest/contracts";

import { EditedFill } from "./EditedFill";
import type { LookEditor } from "./LookEditor.svelte";

/**
 * One of a crest's color layers, as the Mac's `BrowserCrestForgeStage`
 * edits it: the layer as the core shows it for the look
 * (`LookChoices`' crest layers, with its caption, whether the crest draws it
 * and the step that adds it), and a popover step handed on as a
 * `CrestLayerFillEdit`.
 */
export class CrestLayerFill extends EditedFill {
    // #region Variables

    private readonly editor: LookEditor;
    private readonly layer: CrestLayer;

    /** The layer as the core answered it for the look, or null before it has. */
    private get painted(): CrestLayerPaint | null {
        return this.editor.choices?.crestLayers[this.layer.slot] ?? null;
    }

    public get title(): string {
        return this.painted?.title ?? this.layer.title;
    }

    public get drawn(): DrawnFill | null {
        return this.painted?.fill ?? null;
    }

    /** Settled once the core has answered the layers for the look the person's last step made. */
    public get isSettled(): boolean {
        return this.editor.isSettled && this.editor.choicesAreCurrent;
    }

    public get texture(): number | null {
        return null;
    }

    /** Whether the crest draws the layer, so its swatch opens a popover rather than the step that adds it. */
    public get isDrawn(): boolean {
        return this.painted?.isDrawn ?? false;
    }

    /** Whether the stage shows the layer: the crest draws it, or a step adds it. */
    public get isShown(): boolean {
        return this.painted?.isShown ?? this.layer.enablingStep !== null;
    }

    /** What to do to draw the layer, or null where no step adds it. */
    public get hint(): string | null {
        return this.painted?.enablingHint ?? this.layer.enablingHint;
    }

    /** The step that gives the crest the layer, or null where none does. */
    public get enablingStep(): CrestStudioStep | null {
        return this.painted?.enablingStep ?? this.layer.enablingStep;
    }

    // #endregion

    // #region Constructors

    public constructor(editor: LookEditor, layer: CrestLayer) {
        super();
        this.editor = editor;
        this.layer = layer;
    }

    // #endregion

    // #region Actions - Editing

    public commit(fill: ColorFill): void {
        this.editor.editDragging(CrestLayerFillEdit({ layer: this.layer, fill }), this.layer);
    }

    public changeTexture(): void {
        // A crest layer's popover shows no texture.
    }

    // #endregion
}
