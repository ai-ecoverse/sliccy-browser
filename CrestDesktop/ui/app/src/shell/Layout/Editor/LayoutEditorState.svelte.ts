import { SpecialKey } from "../../../core/SpecialKey";
import { ShownPage } from "../../ShownPage";
import { SurfaceFocus } from "../../SurfaceFocus";
import { LayoutEditorKeys } from "./LayoutEditorKeys";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

/** Whether a window's layout editor stands over it, which Customize Layout opens and Done closes. */
export class LayoutEditorState {
    // #region Static Variables

    /** The editor's own surface, which a flyout of its settings floats over. */
    private static readonly surface = ".layout-editor";

    // #endregion

    // #region Variables

    private presented = $state(false);

    /** What the keys do in the editor that shows, which the window hears first. */
    private keys: LayoutEditorKeys | null = null;

    /** What had the keyboard as the editor opened. */
    private previous: Element | null = null;

    /** Whether the editor stands over the window. */
    public get isPresented(): boolean {
        return this.presented;
    }

    // #endregion

    // #region Actions - Presenting

    /** Has the keys go to `session`, the editor that shows. */
    public attach(session: LayoutEditorSession): void {
        this.keys = new LayoutEditorKeys(session);
    }

    /** Lays the editor over the window, or closes the one there, as the command does each time it runs. */
    public toggle(): void {
        if (this.presented) {
            this.done();
            return;
        }
        this.previous = document.activeElement;
        this.presented = true;
    }

    /** Puts the editor away, and gives the page the keyboard. */
    public done(): void {
        if (!this.presented) return;
        const { previous } = this;
        this.presented = false;
        this.keys = null;
        this.previous = null;
        // The editor holds the keyboard until it is on its way out.
        requestAnimationFrame(() => {
            if (!this.presented) ShownPage.focusAgain(previous);
        });
    }

    // #endregion

    // #region Actions - Keyboard

    /**
     * Takes a key while the editor shows, as the Mac's `BrowserLayoutEditorView`
     * does: Escape puts one thing away, Tab goes through the pieces and then on
     * to the controls, the arrows move the picked piece, Enter goes
     * to its settings and Delete takes it out.
     */
    public captureKey(event: KeyboardEvent, isCovered: boolean): void {
        const { keys } = this;
        if (!this.presented || !keys || isCovered || event.defaultPrevented) return;
        if (SurfaceFocus.isOver(LayoutEditorState.surface)) return;
        if (LayoutEditorState.typesInto(event) && !SpecialKey.escape.matches(event)) return;
        if (!keys.take(event)) return;
        event.preventDefault();
        event.stopPropagation();
    }

    /** Whether `event` goes to a field a person types in, or a slider, which keeps its keys. */
    private static typesInto(event: KeyboardEvent): boolean {
        return event.target instanceof HTMLInputElement;
    }

    // #endregion
}
