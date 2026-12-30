import { BrowserCommand } from "@crest/contracts";

import { LayoutEditorText } from "../../shell/Layout/Editor/LayoutEditorText";
import type { WindowCommands } from "../../shell/WindowCommands";
import type { SettingsSearch } from "../SettingsSearch";
import { SettingsOverWindowRow } from "./SettingsOverWindowRow";

/** Opens the layout editor over the window. */
export class SettingsLayoutRow extends SettingsOverWindowRow {
    // #region Variables

    public readonly id = "settings-layout";
    public readonly title = LayoutEditorText.settingsRow;
    public readonly help = LayoutEditorText.settingsHelp;
    public readonly symbol = "rectangle.3.group.fill";
    public readonly command = BrowserCommand.customizeLayout;
    private readonly commands: WindowCommands;

    // #endregion

    // #region Constructors

    public constructor(commands: WindowCommands) {
        super();
        this.commands = commands;
    }

    // #endregion

    // #region Actions - Opening

    public isFoundBy(search: SettingsSearch): boolean {
        return search.findsCommand(this.command, this.title);
    }

    public open(): void {
        this.commands.run(this.command);
    }

    // #endregion
}
