import { FixedShortcut } from "@crest/contracts";

import { ShortcutKeys } from "../../../core/ShortcutKeys";
import { SpecialKey } from "../../../core/SpecialKey";
import type { LayoutEditorSession } from "./LayoutEditorSession.svelte";

/** What the keyboard does in the layout editor, as the Mac's `BrowserLayoutEditorView` hears its keys. */
export class LayoutEditorKeys {
    // #region Variables

    private readonly editor: LayoutEditorSession;

    // #endregion

    // #region Constructors

    public constructor(editor: LayoutEditorSession) {
        this.editor = editor;
    }

    // #endregion

    // #region Actions - Pressing

    /** Does what `event` does in the editor. Answers whether it did anything. */
    public take(event: KeyboardEvent): boolean {
        if (SpecialKey.escape.matches(event)) {
            this.editor.stepBack();
            return true;
        }
        if (event.ctrlKey) return this.turnBack(event);
        if (event.altKey) return false;
        // A control of the tray keeps the keys that move among its own.
        if (LayoutEditorKeys.isOnCanvas(event)) {
            if (SpecialKey.tab.matches(event)) return this.editor.takesChanges && this.editor.pickNext(event.shiftKey);
            if (SpecialKey.returnKey.matches(event)) return this.editor.enterSettings();
            if (this.move(event)) return true;
        }
        return this.remove(event);
    }

    private move(event: KeyboardEvent): boolean {
        const { downArrow, leftArrow, rightArrow, upArrow } = SpecialKey;
        const isAcross = leftArrow.matches(event) || rightArrow.matches(event);
        if (!this.editor.selected || !(isAcross || upArrow.matches(event) || downArrow.matches(event))) return false;
        this.editor.step(leftArrow.matches(event) || upArrow.matches(event), isAcross);
        return true;
    }

    private remove(event: KeyboardEvent): boolean {
        if (!SpecialKey.delete.matches(event) && !SpecialKey.forwardDelete.matches(event)) return false;
        if (!this.editor.selected) return false;
        void this.editor.removePicked();
        return true;
    }

    /** Undoes the last change, or makes it again, on the keys that do anywhere. */
    private turnBack(event: KeyboardEvent): boolean {
        const undoes = LayoutEditorKeys.presses(FixedShortcut.undo, event);
        const redoes = LayoutEditorKeys.presses(FixedShortcut.redo, event);
        const { canRedo, canUndo } = this.editor.history;
        if (undoes && canUndo) this.editor.undo();
        if (redoes && canRedo) this.editor.redo();
        return undoes || redoes;
    }

    private static presses(shortcut: FixedShortcut, event: KeyboardEvent): boolean {
        return shortcut.shortcuts.some(({ keys }) => new ShortcutKeys(keys).matches(event));
    }

    /** Whether the keyboard is on the canvas, rather than on one of the tray's controls. */
    private static isOnCanvas(event: KeyboardEvent): boolean {
        return !(event.target instanceof Element && event.target.closest(".layout-tray"));
    }

    // #endregion
}
