import { MenuSeparatorRow, MenuSubmenuRow, SymbolMenuIcon } from "@crest/contracts";

import { InertLine } from "../../../ContextMenu/InertLine";
import { MenuLine } from "../../../ContextMenu/MenuLine";
import MenuSeparatorRowView from "../../../ContextMenu/MenuSeparatorRowView.svelte";
import MenuSubmenuRowView from "../../../ContextMenu/MenuSubmenuRowView.svelte";
import { MenuView } from "../../../ContextMenu/MenuView";
import { SubmenuLine } from "../../../ContextMenu/SubmenuLine";
import LayoutMenuRowView from "./LayoutMenuRowView.svelte";

// #region Types

/** What a row of the layout editor's menus says and does. */
export interface LayoutMenuItem {
    readonly title: string;
    readonly symbol: string;
    /** Whether it is on, for a row that says so. */
    readonly isOn?: boolean;
    readonly isEnabled?: boolean;
    readonly perform: () => void;
}

// #endregion

/** One row of a menu the layout editor offers of what it holds, on the window's menu layer. */
export class LayoutMenuLine extends MenuLine {
    // #region Variables

    private readonly item: LayoutMenuItem;

    // #endregion

    // #region Constructors

    public constructor(item: LayoutMenuItem) {
        super(MenuView.row(LayoutMenuRowView, { item }), item.title, item.isEnabled ?? true, item.isOn !== undefined);
        this.item = item;
    }

    // #endregion

    // #region Actions - Making

    /** The line between two groups of rows. */
    public static separator(): MenuLine {
        return new InertLine(MenuView.row(MenuSeparatorRowView, { row: MenuSeparatorRow() }), "");
    }

    /** A row that opens `lines` beside it. */
    public static submenu(title: string, symbol: string, lines: readonly MenuLine[]): MenuLine {
        const row = MenuSubmenuRow({ title, icon: SymbolMenuIcon({ symbol }), items: [], isEnabled: true });
        return new SubmenuLine(MenuView.row(MenuSubmenuRowView, { row }), title, true, lines);
    }

    // #endregion

    // #region Actions - Choosing

    public perform(): void {
        this.item.perform();
    }

    // #endregion
}
