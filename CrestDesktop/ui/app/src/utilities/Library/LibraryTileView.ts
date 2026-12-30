import {
    type ArchiveUtilityRow,
    type DownloadUtilityRow,
    type HistoryUtilityRow,
    type SpaceState,
    type UtilityListRow,
    type UtilityListRowVisitor,
    visitUtilityListRow,
} from "@crest/contracts";

import type { Downloads } from "../../Downloads.svelte";
import type { Session } from "../../Session";
import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
import { DownloadRowMenus } from "../../shell/DownloadsPanel/DownloadRowMenus";
import { ArchiveRowModel } from "../ArchiveRowModel";
import { HistoryRowModel } from "../HistoryRowModel";
import type { UtilityListModel } from "../UtilityListModel.svelte";
import { UtilityView } from "../UtilityView";
import ArchiveTile from "./ArchiveTile.svelte";
import DownloadTile from "./DownloadTile.svelte";
import HistoryTile from "./HistoryTile.svelte";

/**
 * Chooses the tile that draws each of the Library's rows through the core's
 * `UtilityListRowVisitor`, as the Mac's `BrowserUtilityGridTile` draws each
 * kind of item: a page closed into the archive, a visit, or a download.
 */
export class LibraryTileView implements UtilityListRowVisitor<UtilityView> {
    // #region Variables

    private readonly list: UtilityListModel;
    private readonly session: Session;
    private readonly space: SpaceState;
    private readonly downloads: Downloads | null;
    private readonly menus: CoreMenuPresenter;

    // #endregion

    // #region Constructors

    public constructor(
        list: UtilityListModel,
        session: Session,
        space: SpaceState,
        downloads: Downloads | null,
        menus: CoreMenuPresenter,
    ) {
        this.list = list;
        this.session = session;
        this.space = space;
        this.downloads = downloads;
        this.menus = menus;
    }

    // #endregion

    // #region Actions - Tiles

    /** The tile that draws `row`, with its props. */
    public of(row: UtilityListRow): UtilityView {
        return visitUtilityListRow(row, this);
    }

    public archiveUtilityRow(row: ArchiveUtilityRow): UtilityView {
        return UtilityView.of(ArchiveTile, { model: new ArchiveRowModel(this.list, this.session, this.space, row) });
    }

    public historyUtilityRow(row: HistoryUtilityRow): UtilityView {
        return UtilityView.of(HistoryTile, { model: new HistoryRowModel(this.list, this.session, this.space, row) });
    }

    public downloadUtilityRow(row: DownloadUtilityRow): UtilityView {
        return UtilityView.of(DownloadTile, {
            row,
            session: this.session,
            downloads: this.downloads,
            menus: new DownloadRowMenus(this.session, this.space, this.menus, this.list),
        });
    }

    // #endregion
}
