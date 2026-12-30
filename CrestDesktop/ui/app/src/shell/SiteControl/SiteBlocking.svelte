<script lang="ts">
    import { BrowserCommand, type SiteBlockingReading } from "@crest/contracts";
    import { glyphs } from "@crest/design";

    import { Switch } from "../../settings/controls";
    import SymbolIcon from "../../SymbolIcon.svelte";

    /**
     * The Ads and Trackers page's switch for the site, as the Mac's
     * `SiteControlsBlockingPage` leads with it: the core's title and whether
     * the site blocks, beside the Settings switch the core prepared.
     */
    let {
        reading,
        detail,
        onToggle,
    }: {
        reading: SiteBlockingReading;
        detail: string;
        onToggle: () => void;
    } = $props();
</script>

<div class="site-control-row site-blocking">
    <SymbolIcon name="checkmark.shield" role={glyphs.row} />
    <span class="words">
        {reading.title}<small>{detail}</small>
    </span>
    <Switch
        checked={reading.switch.isOn}
        label={reading.accessibilityTitle}
        command={BrowserCommand.toggleContentBlocking}
        classes="site-blocking-switch"
        knobClass="site-blocking-knob"
        onChange={onToggle}
    />
</div>

<style>
    .words {
        display: grid;
        flex: 1;
        min-width: 0;
    }

    small {
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-metadata);
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
    }
</style>
