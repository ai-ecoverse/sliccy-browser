import type { LayoutFrame, StandingPiece } from "@crest/contracts";

/** How a group's buttons share its room where it stands, each as parts of the whole, for a larger picture of it. */
export class LayoutGroupPicture {
    // #region Variables

    private readonly buttons: StandingPiece["buttons"];
    private readonly bounds: LayoutFrame;

    // #endregion

    // #region Constructors

    public constructor(buttons: StandingPiece["buttons"]) {
        const frames = buttons.map((button) => button.frame);
        const x = Math.min(...frames.map((frame) => frame.x));
        const y = Math.min(...frames.map((frame) => frame.y));
        this.buttons = buttons;
        this.bounds = {
            x,
            y,
            width: Math.max(...frames.map((frame) => frame.x + frame.width)) - x,
            height: Math.max(...frames.map((frame) => frame.y + frame.height)) - y,
        };
    }

    // #endregion

    // #region Actions - Reading

    /** The part of the group's room the button `cellId` takes, or null where it doesn't stand. */
    public share(cellId: string): LayoutFrame | null {
        const { bounds } = this;
        const frame = this.buttons.find((button) => button.cellId === cellId)?.frame;
        return frame
            ? {
                  x: (frame.x - bounds.x) / bounds.width,
                  y: (frame.y - bounds.y) / bounds.height,
                  width: frame.width / bounds.width,
                  height: frame.height / bounds.height,
              }
            : null;
    }

    // #endregion
}
