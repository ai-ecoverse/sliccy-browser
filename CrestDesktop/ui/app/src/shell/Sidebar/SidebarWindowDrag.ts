import { type ShellTransport, ShellWindowCommand } from "@crest/core-client";

// #region Types

interface SidebarWindowDragInput {
    readonly shell: ShellTransport | null;
}

interface BackgroundPress {
    readonly pointer: number;
    readonly x: number;
    readonly y: number;
}

// #endregion

/** Lets the tab list's background act as a caption after a left mouse drag starts. */
export class SidebarWindowDrag {
    // #region Static Variables

    private static readonly distance = 4;
    private static readonly mouse = "mouse";

    // #endregion

    // #region Variables

    private press: BackgroundPress | null = null;
    private readonly input: SidebarWindowDragInput;

    // #endregion

    // #region Constructors

    public constructor(input: SidebarWindowDragInput) {
        this.input = input;
    }

    // #endregion

    // #region Actions - Pointer

    /** Arms a press on the background itself, leaving rows and other controls to their owners. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }, live: boolean): void {
        if (!live || !this.input.shell || event.target !== event.currentTarget) return;
        if (!event.isPrimary || event.button !== 0 || event.pointerType !== SidebarWindowDrag.mouse) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        this.press = { pointer: event.pointerId, x: event.clientX, y: event.clientY };
    }

    /** Hands the press to the window manager once the pointer moves past the drag threshold. */
    public move(event: PointerEvent & { currentTarget: HTMLElement }): void {
        const press = this.press;
        if (!press || press.pointer !== event.pointerId || event.buttons !== 1) return;
        if (Math.hypot(event.clientX - press.x, event.clientY - press.y) < SidebarWindowDrag.distance) return;
        this.end(event);
        if (event.currentTarget.hasPointerCapture(event.pointerId))
            event.currentTarget.releasePointerCapture(event.pointerId);
        void this.input.shell?.window(ShellWindowCommand.beginMove.name).catch(() => undefined);
    }

    /** Releases a click or cancelled press without starting a move. */
    public end(event: PointerEvent): void {
        if (this.press?.pointer === event.pointerId) this.press = null;
    }

    // #endregion
}
