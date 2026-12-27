import { type FixedShortcut, type KeyCap, SettingsLabel, TextFormat } from "@crest/contracts";

import { ShortcutQuestion } from "./ShortcutQuestion";
import type { ShortcutRequest } from "./ShortcutRequest";
import type { ShortcutsModel } from "./ShortcutsModel.svelte";

/** The keys can't be the row's, so the person may press others. */
export class UnusableKeysQuestion extends ShortcutQuestion {
    // #region Variables

    public get answerTitle(): SettingsLabel {
        return SettingsLabel.tryOtherKeys;
    }

    // #endregion

    // #region Actions - Making

    /** The core can bind the keys to nothing, as the Mac's `BrowserShortcutInvalid`. */
    public static invalid(request: ShortcutRequest): UnusableKeysQuestion {
        return new UnusableKeysQuestion(request, [], request.subject.usableKeys.text);
    }

    /** The system keeps the keys for `shortcut`, as the Mac's `BrowserShortcutReserved`. */
    public static kept(
        request: ShortcutRequest,
        caps: readonly KeyCap[],
        shortcut: FixedShortcut,
    ): UnusableKeysQuestion {
        const message = TextFormat.shared.format(SettingsLabel.keptFor.text, [shortcut.title]);
        return new UnusableKeysQuestion(request, caps, message);
    }

    // #endregion

    // #region Actions - Answering

    public answer(model: ShortcutsModel): void {
        model.beginRecording(this.request.subject, this.request.rowId);
    }

    // #endregion
}
