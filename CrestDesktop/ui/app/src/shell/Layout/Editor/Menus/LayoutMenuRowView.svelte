<script lang="ts">
    import { SymbolMenuIcon } from "@crest/contracts";

    import MenuItemRow from "../../../ContextMenu/MenuItemRow.svelte";
    import type { MenuPanel } from "../../../ContextMenu/MenuPanel.svelte";
    import SymbolMenuIconView from "../../../ContextMenu/SymbolMenuIconView.svelte";
    import type { LayoutMenuItem } from "./LayoutMenuLine";

    /** A row of the layout editor's menus: the checkmark where it is on, its symbol and its title. */
    let { item, panel, index }: { item: LayoutMenuItem; panel: MenuPanel; index: number } = $props();
</script>

<MenuItemRow
    {panel}
    {index}
    enabled={item.isEnabled ?? true}
    checkable={item.isOn !== undefined}
    checked={item.isOn ?? false}
>
    <SymbolMenuIconView icon={SymbolMenuIcon({ symbol: item.symbol })} />
    <span class="context-menu-title">{item.title}</span>
</MenuItemRow>
