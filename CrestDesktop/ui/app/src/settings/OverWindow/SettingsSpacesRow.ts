import { BrowserCommand } from "@crest/contracts";

import { SpaceBoardState } from "../../library/SpaceBoard/SpaceBoardState.svelte";
import { SpaceBoardText } from "../../library/SpaceBoard/SpaceBoardText";
import type { Session } from "../../Session";
import type { SettingsSearch } from "../SettingsSearch";
import { SettingsOverWindowRow } from "./SettingsOverWindowRow";

/** Opens the Space manager, where the Spaces are arranged and each one's settings open beside its card. */
export class SettingsSpacesRow extends SettingsOverWindowRow {
    // #region Variables

    public readonly id = "settings-spaces";
    public readonly title = SpaceBoardText.spaces;
    public readonly help = SpaceBoardText.opensBoard;
    public readonly symbol = "rectangle.split.3x1.fill";
    public readonly command = BrowserCommand.showSpaces;
    private readonly session: Session;

    // #endregion

    // #region Constructors

    public constructor(session: Session) {
        super();
        this.session = session;
    }

    // #endregion

    // #region Actions - Opening

    public isFoundBy(search: SettingsSearch): boolean {
        return search.findsSpace(this.title);
    }

    public open(): void {
        SpaceBoardState.of(this.session)?.present();
    }

    // #endregion
}
