<script lang="ts">
    import type { LayoutFaceProps } from "./Faces/LayoutFaceProps";
    import { LayoutFaceRegistry } from "./Faces/LayoutFaceRegistry";

    /** A piece as the editor pictures it, still: no press of the piece's own reaches it. */
    let { piece, form, room, contents }: LayoutFaceProps = $props();

    const Face = $derived(LayoutFaceRegistry.of(piece));
</script>

<span
    class={["layout-face", form.name]}
    style:--sidebar-corner-radius="{contents.session.appearance.current.cornerRadius}px"
    aria-hidden="true"
    inert
>
    <Face {piece} {form} {room} {contents} />
</span>
