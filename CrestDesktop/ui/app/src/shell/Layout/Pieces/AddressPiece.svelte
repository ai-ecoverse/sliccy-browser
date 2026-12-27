<script lang="ts">
    import { BrowserCommand } from "@crest/contracts";
    import { motion } from "@crest/design";

    import { Presence } from "../../../animation/Presence";
    import LibrarySearch from "../../../utilities/Library/LibrarySearch.svelte";
    import PageAddress from "../../Sidebar/PageAddress.svelte";
    import { LayoutButtonRegistry } from "../LayoutButtonRegistry";
    import type { LayoutPieceProps } from "../LayoutPieceProps";
    import CommandPieceButton from "./CommandPieceButton.svelte";

    /**
     * The address field. The Library's search takes its place while the
     * Library is open beside it, as tall as it, so the pages under it keep
     * their place while they slide, as the Mac's sidebar chrome swaps them. Down a rail it is a
     * button that opens the field.
     */
    let { piece, form, pieces, run }: LayoutPieceProps = $props();

    /** The field fades as the Library's search takes its place. */
    const swap = { pose: { opacity: 0 }, timing: motion.spaceSwipe };
</script>

{#snippet renderHeld(command: BrowserCommand)}
    {@const Button = LayoutButtonRegistry.of(command)}
    {#if Button}<Button {command} {pieces} />{/if}
{/snippet}

{#if form.isRail}
    <CommandPieceButton command={BrowserCommand.openLocation} {pieces} />
{:else}
    {@render field()}
{/if}

{#snippet field()}
    <div class="address-area address-stack">
        {#if pieces.showsSearch(piece)}
            <div class="address-layer" transition:Presence.transition={swap}>
                <LibrarySearch presentation={pieces.utilities} space={pieces.space} />
            </div>
        {:else}
            <div class="address-layer" transition:Presence.transition={swap}>
                <PageAddress
                    session={pieces.session}
                    menus={pieces.menus}
                    browsing={pieces.browsing}
                    space={pieces.space}
                    worn={pieces.worn}
                    page={pieces.page}
                    tab={pieces.shownTab}
                    pageKeysActHere={pieces.keysActHere}
                    held={pieces.held(piece).filter(({ id }) => !run?.leavesOut(id))}
                    asksForSite={pieces.asksFrom(piece)}
                    {renderHeld}
                />
            </div>
        {/if}
    </div>
{/snippet}
