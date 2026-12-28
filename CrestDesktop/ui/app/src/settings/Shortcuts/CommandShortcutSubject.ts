import {
    AssignShortcut,
    type BrowserCommand,
    type Intent,
    type KeyCombination,
    ReassignShortcut,
    ReclaimShortcut,
    ResetShortcut,
    SettingsLabel,
    UnassignShortcut,
} from "@crest/contracts";

import { ShortcutSubject } from "./ShortcutSubject";

/** One command, which can have any keys the core takes. */
export class CommandShortcutSubject extends ShortcutSubject {
    // #region Variables

    public readonly command: BrowserCommand;

    public get title(): string {
        return this.command.title;
    }

    public get keysPrompt(): SettingsLabel {
        return SettingsLabel.pressKeys;
    }

    public get usableKeys(): SettingsLabel {
        return SettingsLabel.usableShortcutKeys;
    }

    public get clearing(): Intent {
        return UnassignShortcut({ command: this.command });
    }

    // #endregion

    // #region Constructors

    public constructor(command: BrowserCommand) {
        super();
        this.command = command;
    }

    // #endregion

    // #region Actions - Shortcuts

    public assigning(keys: KeyCombination, takesKeys: boolean): Intent {
        const change = { command: this.command, keys };
        return takesKeys ? ReassignShortcut(change) : AssignShortcut(change);
    }

    public resetting(takesKeys: boolean): Intent {
        const change = { command: this.command };
        return takesKeys ? ReclaimShortcut(change) : ResetShortcut(change);
    }

    // #endregion
}
