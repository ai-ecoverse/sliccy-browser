import { InterfaceLayoutDirection } from "@crest/contracts";

/** Which way the window reads, as its document's direction says. */
export class ReadingDirection {
    // #region Static Variables

    public static get current(): InterfaceLayoutDirection {
        return document.documentElement.matches(":dir(rtl)")
            ? InterfaceLayoutDirection.rightToLeft
            : InterfaceLayoutDirection.leftToRight;
    }

    // #endregion
}
