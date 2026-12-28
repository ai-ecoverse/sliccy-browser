<script lang="ts">
    import { glyphs } from "@crest/design";

    import { CommandTooltip } from "../../keys/CommandTooltip.svelte";
    import SymbolIcon from "../../SymbolIcon.svelte";
    import { LibraryCalendarModel } from "./LibraryCalendarModel.svelte";

    /**
     * BrowserLibraryDateRange: the month and its neighbours, the week's
     * initials, then the month's days as round chrome buttons. The range's
     * ends stand on circles of Crest blue and the days between on a band of
     * it, rounded where a week or the month breaks it.
     */
    let { calendar }: { calendar: LibraryCalendarModel } = $props();
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div class="library-calendar" onpointerleave={() => calendar.point(null)}>
    <div class="month">
        <strong>{calendar.title}</strong>
        <button
            type="button"
            class="chrome-button"
            aria-label={LibraryCalendarModel.previousMonth}
            data-testid="library-range-previous-month"
            onclick={() => calendar.move(-1)}
            {@attach CommandTooltip.of(() => ({ title: LibraryCalendarModel.previousMonth }))}
        >
            <SymbolIcon name="chevron.backward" role={glyphs.compactControl} />
        </button>
        <button
            type="button"
            class="chrome-button"
            aria-label={LibraryCalendarModel.nextMonth}
            disabled={!calendar.showsNextMonth}
            data-testid="library-range-next-month"
            onclick={() => calendar.move(1)}
            {@attach CommandTooltip.of(() => ({ title: LibraryCalendarModel.nextMonth }))}
        >
            <SymbolIcon name="chevron.forward" role={glyphs.compactControl} />
        </button>
    </div>
    <div class="days" role="group" aria-label={calendar.title}>
        {#each calendar.initials as initial, index (index)}
            <span class="initial" aria-hidden="true">{initial}</span>
        {/each}
        {#each calendar.weeks as week, row (row)}
            {#each week as day, column (`${row}-${column}`)}
                {#if day}
                    {@const band = calendar.band(day)}
                    <span class="day">
                        {#if band}
                            <span
                                class={["band", band.opens && "opens", band.closes && "closes"]}
                                style:inset-inline-start={band.start}
                                style:inset-inline-end={band.end}
                            ></span>
                        {/if}
                        <button
                            type="button"
                            class={["chrome-button", calendar.isEnd(day) && "end", calendar.isToday(day) && "today"]}
                            aria-label={calendar.label(day)}
                            aria-pressed={calendar.isEnd(day)}
                            disabled={calendar.isFuture(day)}
                            data-testid={`library-range-day-${day.getDate()}`}
                            onpointerenter={() => calendar.point(day)}
                            onclick={() => calendar.choose(day)}
                        >
                            {calendar.number(day)}
                        </button>
                    </span>
                {:else}
                    <span></span>
                {/if}
            {/each}
        {/each}
    </div>
</div>

<style>
    .library-calendar {
        --library-day: calc(var(--crest-sidebar-pointer-target) + 2px);
        display: flex;
        flex-direction: column;
        gap: var(--crest-space-extraSmall);
        padding-block: var(--crest-space-extraSmall);
    }

    .month {
        display: flex;
        align-items: center;
        gap: var(--crest-space-extraExtraSmall);
    }

    .month strong {
        flex: 1;
        min-width: 0;
        padding-inline-start: var(--crest-space-extraSmall);
        overflow: hidden;
        white-space: nowrap;
        text-overflow: ellipsis;
        font: var(--crest-type-body);
        font-weight: 600;
    }

    .chrome-button {
        width: var(--library-day);
        height: var(--library-day);
        border-radius: 50%;
        color: inherit;
        font: var(--crest-type-note);
        font-variant-numeric: tabular-nums;
    }

    .days {
        display: grid;
        grid-template-columns: repeat(7, minmax(0, 1fr));
        row-gap: var(--crest-space-extraExtraSmall);
    }

    .initial {
        text-align: center;
        color: var(--prompt-ink-secondary);
        font: var(--crest-type-compact-metadata);
        font-weight: 600;
    }

    .day {
        position: relative;
        display: grid;
        place-items: center;
        height: var(--library-day);
    }

    .band {
        position: absolute;
        inset-block: 0;
        background: color-mix(
            in srgb,
            var(--site-accent-fill) calc(100% * var(--crest-opacity-selection)),
            transparent
        );
        pointer-events: none;
    }

    .band.opens {
        border-start-start-radius: calc(var(--library-day) / 2);
        border-end-start-radius: calc(var(--library-day) / 2);
    }

    .band.closes {
        border-start-end-radius: calc(var(--library-day) / 2);
        border-end-end-radius: calc(var(--library-day) / 2);
    }

    .today {
        color: var(--site-accent);
        font-weight: 600;
    }

    .end {
        background: var(--site-accent-fill);
        color: white;
        font-weight: 600;
    }

    .chrome-button:disabled {
        color: var(--prompt-ink-secondary);
        opacity: var(--crest-opacity-disabled);
    }
</style>
