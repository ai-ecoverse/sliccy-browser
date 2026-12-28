<script lang="ts">
    import { glyphs } from "@crest/design";

    import ChromeButton from "./ChromeButton.svelte";
    import type { NavigationButtonsModel } from "./NavigationButtonsModel.svelte";
    import type { NavigationHistoryControl } from "./NavigationHistoryControl";

    /** Back or Forward, whose history opens when right-clicked or held. */
    let {
        model,
        control,
        keysActHere = true,
    }: {
        model: NavigationButtonsModel;
        control: NavigationHistoryControl;
        /** Whether the window's keys act on the page the button steps. */
        keysActHere?: boolean;
    } = $props();
</script>

<!-- The span hears the right click and the held press, which a disabled button would swallow. -->
<span
    class="navigation-history-control"
    role="presentation"
    onpointerdown={(event) => model.press(control, event)}
    onpointermove={(event) => model.pointerMoved(event)}
    onpointerup={() => model.releaseHold()}
    onpointercancel={() => model.releaseHold()}
    onpointerleave={() => model.releaseHold()}
    oncontextmenu={(event) => model.openMenu(control, event)}
>
    <ChromeButton
        symbol={control.symbol}
        label={control.command.title}
        command={control.command}
        {keysActHere}
        disabled={!model.isAvailable(control)}
        className="navigation-button"
        role={glyphs.toolbar}
        size={23}
        onClick={(_button, event) => model.navigate(control, event)}
    />
</span>
