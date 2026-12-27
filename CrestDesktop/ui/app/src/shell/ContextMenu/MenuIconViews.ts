import {
    type FolderMenuIcon,
    type MenuIcon,
    type MenuIconVisitor,
    type SpaceCrestMenuIcon,
    type SymbolMenuIcon,
    type TintedSymbolMenuIcon,
    visitMenuIcon,
} from "@crest/contracts";

import { MenuView } from "./MenuView";
import SpaceCrestMenuIconView from "./SpaceCrestMenuIconView.svelte";
import SymbolMenuIconView from "./SymbolMenuIconView.svelte";
import TintedSymbolMenuIconView from "./TintedSymbolMenuIconView.svelte";

/**
 * Chooses the component that draws a menu row's icon through the core's
 * `MenuIconVisitor`, as every row of the Mac's menus shows one: an SF Symbol
 * for an action, one in a folder's colour, or a Space's crest.
 */
export class MenuIconViews implements MenuIconVisitor<MenuView> {
    // #region Static Variables

    /** The icons' views, which keep nothing of their own. */
    public static readonly shared = new MenuIconViews();

    // #endregion

    // #region Actions - Icons

    /** The component that draws `icon`, with its props. */
    public of(icon: MenuIcon): MenuView {
        return visitMenuIcon(icon, this);
    }

    public symbolMenuIcon(icon: SymbolMenuIcon): MenuView {
        return MenuView.of(SymbolMenuIconView, { icon });
    }

    public tintedSymbolMenuIcon(icon: TintedSymbolMenuIcon): MenuView {
        return MenuView.of(TintedSymbolMenuIconView, { icon });
    }

    public folderMenuIcon(icon: FolderMenuIcon): MenuView {
        return MenuView.of(TintedSymbolMenuIconView, { icon });
    }

    public spaceCrestMenuIcon(icon: SpaceCrestMenuIcon): MenuView {
        return MenuView.of(SpaceCrestMenuIconView, { icon });
    }

    // #endregion
}
