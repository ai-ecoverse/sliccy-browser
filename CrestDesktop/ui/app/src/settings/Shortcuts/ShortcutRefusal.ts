import { type KeyCap, RejectionResponder, type ShortcutInUse, type ShortcutIsFixed } from "@crest/contracts";

import { KeysInUseQuestion } from "./KeysInUseQuestion";
import type { ShortcutQuestion } from "./ShortcutQuestion";
import type { ShortcutRequest } from "./ShortcutRequest";
import { UnusableKeysQuestion } from "./UnusableKeysQuestion";

// #region Types

/** The change the core refused, and its keys as they are written. */
interface RefusedShortcut {
    readonly request: ShortcutRequest;
    readonly caps: readonly KeyCap[];
}

// #endregion

/** What a row asks about each of the core's refusals of new keys, or nothing for one that is not about them. */
export class ShortcutRefusal extends RejectionResponder<RefusedShortcut, ShortcutQuestion> {
    // #region Static Variables

    public static readonly shared = new ShortcutRefusal();

    // #endregion

    // #region Actions - Asking

    public override shortcutInUse(refusal: ShortcutInUse, { request, caps }: RefusedShortcut): ShortcutQuestion {
        return new KeysInUseQuestion(request, caps, refusal);
    }

    public override shortcutIsFixed(refusal: ShortcutIsFixed, { request, caps }: RefusedShortcut): ShortcutQuestion {
        return UnusableKeysQuestion.kept(request, caps, refusal.shortcut);
    }

    public override invalidShortcut(_refusal: unknown, { request }: RefusedShortcut): ShortcutQuestion {
        return UnusableKeysQuestion.invalid(request);
    }

    // #endregion
}
