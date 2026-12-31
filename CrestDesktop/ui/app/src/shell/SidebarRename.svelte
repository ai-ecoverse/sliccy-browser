<script lang="ts">
    import { Sheet } from "./prompts/PromptSheet";
    import type { SidebarDialog } from "./Sidebar/WindowSidebar.svelte";
    import { SidebarRenameModel } from "./SidebarRenameModel.svelte";

    /** Renames what has no room for a field of its own, a pinned tile or a rail's icon, in a dialog. */
    let {
        dialog,
        onDone,
    }: {
        dialog: SidebarDialog;
        onDone: () => void;
    } = $props();

    /** Another row's rename, asked meanwhile, starts from its own title. */
    const model = $derived(
        new SidebarRenameModel(dialog, {
            done() {
                onDone();
            },
        }),
    );
</script>

<Sheet
    title={model.heading}
    primary={model.confirmLabel}
    secondary={model.cancelLabel}
    onPrimary={() => model.commit()}
    onEscape={() => model.cancel()}
>
    {#key model}
        <input
            class="sheet-field"
            placeholder={model.fieldLabel}
            aria-label={model.fieldLabel}
            bind:value={model.title}
            onfocusin={(event) => event.currentTarget.select()}
            data-autofocus="true"
            {@attach model.focus()}
        />
    {/key}
</Sheet>
