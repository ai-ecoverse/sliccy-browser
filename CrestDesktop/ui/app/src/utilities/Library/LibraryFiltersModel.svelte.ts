import {
    ChooseLibraryLayout,
    ClearLibrary,
    type LibraryChip,
    type LibraryField,
    LibraryLayout,
    type LibrarySelection,
    type UtilitySurface,
} from "@crest/contracts";

import type { Session } from "../../Session";
import type { UtilityListModel } from "../UtilityListModel.svelte";
import type { UtilityPresentation } from "../UtilityPresentation.svelte";
import { LibraryCalendarModel } from "./LibraryCalendarModel.svelte";
import { LibraryFilterOption } from "./LibraryFilterOption";

// #region Types

interface LibraryReview {
    readonly surface: UtilitySurface;
    readonly selection: LibrarySelection;
    readonly count: number;
    readonly title: string;
    readonly lines: string[];
    readonly scope: string;
}

// #endregion

/**
 * BrowserLibraryFilters and BrowserLibraryFilterEditor on the Mac: the strip's
 * chips, and the flyout's pages, the fields first, then one field's choices or
 * text, then Date's custom range. Only the answer to the current search may
 * open a review.
 */
export class LibraryFiltersModel {
    // #region Static Variables

    private static readonly thisYearDays = new Intl.DateTimeFormat(undefined, { month: "short", day: "numeric" });
    private static readonly days = new Intl.DateTimeFormat(undefined, {
        year: "numeric",
        month: "short",
        day: "numeric",
    });
    public static readonly filters = "Filters";
    public static readonly customRange = "Custom Range";
    public static readonly add = "Add Filter";
    public static readonly remove = "Remove Filter";
    public static readonly clear = "Clear";
    public static readonly reset = "Reset";
    public static readonly resetFilters = "Reset Filters";
    public static readonly cancel = "Cancel";
    public static readonly back = "Back";
    public static readonly applyRange = "Apply Range";
    public static readonly include = "Include";
    public static readonly exclude = "Exclude";
    public static readonly applied = "Applied";

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly list: UtilityListModel;
    private readonly presentation: UtilityPresentation;
    private editing = $state.raw<LibraryChip | null>(null);
    public anchor = $state.raw<DOMRect | null>(null);
    public review = $state.raw<LibraryReview | null>(null);
    /** The field whose page the flyout shows, or null on the page of fields. */
    public field = $state.raw<LibraryField | null>(null);
    public value = $state("");
    public excluded = $state(false);
    /** Whether the flyout shows the field's custom range. */
    public showsRange = $state(false);
    public readonly calendar = new LibraryCalendarModel();

    /** Website and Date on the first card, the view's other fields on the second. */
    public get fieldGroups(): readonly (readonly LibraryField[])[] {
        const fields = this.list.surface.fields;
        return [
            fields.filter((field) => field.suggestsHosts || field.offersRange),
            fields.filter((field) => !field.suggestsHosts && !field.offersRange),
        ].filter((group) => group.length > 0);
    }
    public get filterLabel(): string {
        return this.list.surface.filterLabel;
    }
    public get heading(): string {
        return this.list.surface.libraryViewTitle;
    }
    /** The title of the page the flyout shows. */
    public get pageTitle(): string {
        return this.showsRange ? LibraryFiltersModel.customRange : (this.field?.label ?? this.filterLabel);
    }
    /** The days the custom range covers, under its page's title. */
    public get pageSubtitle(): string | null {
        const start = this.calendar.start;
        return this.showsRange && start ? this.days(start, this.calendar.end ?? start) : null;
    }
    public get nextLayout(): LibraryLayout {
        return LibraryLayout.all.find((candidate) => candidate !== this.list.layout) ?? this.list.layout;
    }
    public get websites(): readonly string[] {
        const query = this.value.trim().toLowerCase();
        return (this.list.reviewed?.websites ?? []).filter((host) => host.toLowerCase().includes(query)).slice(0, 100);
    }
    /** The rows the field's page offers: its choices, or the text typed and the websites that match it. */
    public get options(): readonly LibraryFilterOption[] {
        const field = this.field;
        if (!field) return [];
        if (field.choices.length)
            return field.choices.map((choice) => LibraryFilterOption.choice(field, choice, this.excluded, this.chips));
        const typed = this.value.trim();
        const hosts = field.suggestsHosts ? this.websites : [];
        const offersTyped = typed.length > 0 && !hosts.some((host) => host.toLowerCase() === typed.toLowerCase());
        const typedChip: LibraryChip = {
            field,
            choice: null,
            value: typed,
            excluded: this.excluded,
            start: null,
            until: null,
        };
        return [
            ...(offersTyped ? [LibraryFilterOption.typed(field, typed, this.excluded, this.title(typedChip))] : []),
            ...hosts.map((host) => LibraryFilterOption.host(field, host, this.excluded, this.chips)),
        ];
    }
    /** The range the chip being edited covers, beside Custom Range. */
    public get customRangeValue(): string | null {
        const editing = this.editing;
        return editing?.start ? this.name(editing) : null;
    }
    public get chips(): readonly LibraryChip[] {
        return this.presentation.chips;
    }
    public get hasSeveral(): boolean {
        return this.chips.length > 1;
    }
    public get acceptsText(): boolean {
        return this.field?.choices.length === 0;
    }
    public get canExclude(): boolean {
        return !this.field?.offersRange;
    }
    public get canApplyRange(): boolean {
        return this.calendar.start !== null;
    }
    public get selection(): LibrarySelection | null {
        const answer = this.list.reviewed;
        return answer && "selection" in answer ? answer.selection : null;
    }
    public get count(): number {
        const set = this.selection;
        return set ? set.history.length + set.archive.length + set.downloads.length : 0;
    }
    public get clearTitle(): string {
        return `${LibraryFiltersModel.clear} ${this.count}`;
    }
    public get clearHelp(): string {
        return `Clear ${this.count} from ${this.heading}`;
    }

    // #endregion

    // #region Constructors

    public constructor(session: Session, list: UtilityListModel, presentation: UtilityPresentation) {
        this.session = session;
        this.list = list;
        this.presentation = presentation;
    }

    // #endregion

    // #region Actions - Wording

    public static focus(input: HTMLInputElement): void {
        input.focus({ preventScroll: true });
        input.select();
    }

    /** What the chip matches, without its field: a choice, a range of days or the text it looks for. */
    public name(chip: LibraryChip): string {
        if (chip.choice) return chip.choice.title;
        if (chip.start && chip.until) return this.days(chip.start, new Date(chip.until.getTime() - 1));
        return chip.value;
    }

    /** The chip as its capsule reads: a website or a choice names itself, while text names its field. */
    public title(chip: LibraryChip): string {
        const named = chip.choice || chip.start || chip.field.suggestsHosts;
        const shown = named ? this.name(chip) : `${chip.field.label} · ${this.name(chip)}`;
        return chip.excluded ? `Exclude ${shown}` : shown;
    }

    /** The chip as its field's row in the flyout shows it. */
    public summary(chip: LibraryChip): string {
        return chip.excluded ? `Exclude ${this.name(chip)}` : this.name(chip);
    }

    public removeLabel(chip: LibraryChip): string {
        return `Remove ${this.title(chip)}`;
    }

    /** What a field's row shows: the one filter it applies, or how many. */
    public fieldValue(field: LibraryField): string | null {
        const applied = this.chips.filter((chip) => chip.field === field);
        return applied.length === 1 ? this.summary(applied[0]) : applied.length ? `${applied.length}` : null;
    }

    public applies(field: LibraryField): boolean {
        return this.chips.some((chip) => chip.field === field);
    }

    /** Days as short as they read: one day alone, and a range within this year without its year. */
    private days(first: Date, last: Date): string {
        const year = new Date().getFullYear();
        const thisYear = first.getFullYear() === year && last.getFullYear() === year;
        const format = thisYear ? LibraryFiltersModel.thisYearDays : LibraryFiltersModel.days;
        return format.formatRange(first, last < first ? first : last);
    }

    // #endregion

    // #region Actions - Filtering

    public setExcluded(excluded: boolean): void {
        this.excluded = excluded;
    }

    public open(element: Element, chip: LibraryChip | null = null): void {
        this.review = null;
        this.anchor = element.getBoundingClientRect();
        this.editing = chip;
        this.field = chip?.field ?? null;
        this.excluded = chip?.excluded ?? false;
        // A website is picked from the list, which opens unfiltered; text opens as it was typed, to change it.
        this.value = chip && !chip.field.suggestsHosts ? chip.value : "";
        this.showsRange = Boolean(chip?.start);
        const today = LibraryCalendarModel.dayOf(new Date());
        this.calendar.reset(chip?.start ?? today, chip?.until ? new Date(chip.until.getTime() - 1) : today);
    }

    public showRange(): void {
        this.showsRange = true;
    }

    public back(): void {
        if (this.showsRange) this.showsRange = false;
        else this.choose(null);
    }

    public choose(field: LibraryField | null): void {
        this.field = field;
        this.value = "";
        this.excluded = false;
    }

    /** Return adds the text typed, as its row does. */
    public submit(event: SubmitEvent): void {
        event.preventDefault();
        const field = this.field;
        const value = this.value.trim();
        if (field && value) this.add({ field, choice: null, value, excluded: this.excluded, start: null, until: null });
    }

    /** Adds `chip` in place of the one being edited and any it repeats; Date keeps one range. */
    public add(chip: LibraryChip): void {
        const field = chip.field;
        const keep = this.chips.filter(
            (other) =>
                other !== this.editing &&
                (other.field !== field ||
                    (!field.offersRange && (other.choice !== chip.choice || other.value !== chip.value))),
        );
        this.presentation.chips = [...keep, chip];
        this.close();
    }

    /** Applies the days chosen, both ends included: the chip keeps the midnight after the last. */
    public applyRange(): void {
        const field = this.field;
        const start = this.calendar.start;
        if (!field || !start) return;
        const last = this.calendar.end ?? start;
        const until = new Date(last.getFullYear(), last.getMonth(), last.getDate() + 1);
        this.add({ field, choice: null, value: "", excluded: false, start, until });
    }

    public remove(chip: LibraryChip): void {
        this.presentation.chips = this.chips.filter((item) => item !== chip);
    }
    public reset(): void {
        this.presentation.chips = [];
    }
    public close(): void {
        this.anchor = null;
        this.review = null;
    }

    // #endregion

    // #region Actions - Clearing

    public confirm(element: Element): void {
        const selection = this.selection;
        if (!selection || !this.count) return;
        const lines: string[] = [];
        if (selection.history.length) lines.push(`History entries: ${selection.history.length}`);
        if (selection.archive.length) lines.push(`Archived tabs: ${selection.archive.length}`);
        if (selection.downloads.length)
            lines.push(`Download records: ${selection.downloads.length}`, "Downloaded files stay on disk.");
        const title = `Clear ${this.count} from ${this.heading}?`;
        const scope = [this.presentation.searchText, ...this.chips.map((chip) => this.title(chip))]
            .filter(Boolean)
            .join(" · ");
        this.review = { selection, surface: this.list.surface, count: this.count, title, scope, lines };
        this.anchor = element.getBoundingClientRect();
    }

    public clear(): void {
        const review = this.review;
        this.close();
        if (
            !review ||
            this.presentation.space?.id !== this.list.spaceId ||
            this.presentation.surface !== review.surface
        )
            return;
        void this.session.core
            .send(
                ClearLibrary({
                    workspaceId: this.session.workspaceId,
                    spaceId: this.list.spaceId,
                    surface: review.surface,
                    selection: review.selection,
                }),
            )
            .catch(() => undefined);
    }

    // #endregion

    // #region Actions - Layout

    public switchLayout(): void {
        void this.session.core.send(ChooseLibraryLayout({ layout: this.nextLayout })).catch(() => undefined);
    }

    // #endregion
}
