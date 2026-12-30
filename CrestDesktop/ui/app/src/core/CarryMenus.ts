/**
 * Keeps the window's menus shut while something is carried, whatever button
 * asks for one. Windows opens a menu as the button comes up, so one held
 * down past the end of the carry opens none either.
 */
export class CarryMenus {
    // #region Static Variables

    private static readonly menuButton = 2;

    // #endregion

    // #region Variables

    private readonly carries: () => boolean;
    private watching: AbortController | null = null;
    /** Whether the menu button went down during the carry, and its menu has yet to be asked for. */
    private isOwed = false;

    // #endregion

    // #region Constructors

    /** Keeps menus shut while `carries` answers that something is carried. */
    public constructor(carries: () => boolean) {
        this.carries = carries;
    }

    // #endregion

    // #region Actions - Watching

    /** Begins with a press that may carry something. */
    public watch(): void {
        this.stop();
        this.watching = new AbortController();
        const options = { capture: true, signal: this.watching.signal };
        window.addEventListener("pointermove", (move) => this.follow(move), options);
        window.addEventListener("contextmenu", (menu) => this.refuse(menu), options);
    }

    /** The press is over, once the menu it still owes was asked for or the person does something else. */
    public rest(): void {
        if (!this.watching) return;
        if (!this.isOwed) {
            this.stop();
            return;
        }
        const options = { capture: true, signal: this.watching.signal };
        window.addEventListener("pointerdown", () => this.stop(), options);
        window.addEventListener("keydown", () => this.stop(), options);
    }

    /** A button that goes down beside a held one reaches the window as a move. */
    private follow(move: PointerEvent): void {
        if (move.button !== CarryMenus.menuButton || !this.carries()) return;
        // Coming up, the button asks for the menu it owes, if any.
        if (move.buttons & CarryMenus.menuButton) this.isOwed = true;
    }

    private refuse(menu: MouseEvent): void {
        const isOver = !this.carries();
        if (isOver && !this.isOwed) return;
        this.isOwed = false;
        menu.preventDefault();
        menu.stopPropagation();
        if (isOver) this.stop();
    }

    private stop(): void {
        this.watching?.abort();
        this.watching = null;
        this.isOwed = false;
    }

    // #endregion
}
