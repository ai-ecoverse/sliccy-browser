import { type LayoutRefused, RejectionResponder } from "@crest/contracts";

/** What the editor says of a change the core refused for the layout it would leave, in the broken rule's own words. */
export class LayoutRefusal extends RejectionResponder<void, string> {
    // #region Static Variables

    public static readonly shared = new LayoutRefusal();

    // #endregion

    // #region Actions - Responding

    public override layoutRefused(refused: LayoutRefused): string {
        return refused.problem.message;
    }

    // #endregion
}
