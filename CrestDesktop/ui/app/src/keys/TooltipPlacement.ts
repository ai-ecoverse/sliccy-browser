import { DesignSpacing } from "@crest/contracts";

/**
 * Where a tooltip stands, as the Mac's `CrestTooltipPresenter` places it:
 * centred under its control, or under the pointer for a control wider than
 * the tooltip, or over it where the window ends below, and inside the window.
 */
export class TooltipPlacement {
    // #region Static Variables

    private static readonly gap = DesignSpacing.small.points;
    private static readonly windowInset = DesignSpacing.extraSmall.points;

    // #endregion

    // #region Variables

    private readonly control: DOMRect;
    private readonly pointerX: number;

    // #endregion

    // #region Constructors

    public constructor(control: DOMRect, pointerX: number) {
        this.control = control;
        this.pointerX = pointerX;
    }

    // #endregion

    // #region Actions - Placing

    /** Puts the tooltip's element in its place, growing from the edge beside the control. */
    public place(bubble: HTMLElement): void {
        const { control } = this;
        const { gap, windowInset } = TooltipPlacement;
        const { offsetWidth: width, offsetHeight: height } = bubble;
        const center = control.width > width ? this.pointerX : control.left + control.width / 2;
        const below = control.bottom + gap;
        const isBelow = below + height <= window.innerHeight - windowInset;
        const left = Math.max(windowInset, Math.min(center - width / 2, window.innerWidth - windowInset - width));
        const top = isBelow ? below : Math.max(windowInset, control.top - gap - height);
        Object.assign(bubble.style, {
            left: `${Math.round(left)}px`,
            top: `${Math.round(top)}px`,
            transformOrigin: isBelow ? "top" : "bottom",
        });
    }

    // #endregion
}
