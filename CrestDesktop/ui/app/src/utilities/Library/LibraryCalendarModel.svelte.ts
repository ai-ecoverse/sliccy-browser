// #region Types

/** Where a day's part of the range's band runs within its cell, and which of its ends round off. */
export interface LibraryCalendarBand {
    readonly start: string;
    readonly end: string;
    readonly opens: boolean;
    readonly closes: boolean;
}

interface LibraryCalendarRange {
    readonly first: Date;
    readonly last: Date;
}

/** A locale's week, which Chromium reads through either name. */
interface LibraryWeekLocale {
    getWeekInfo?(): { readonly firstDay: number };
    readonly weekInfo?: { readonly firstDay: number };
}

// #endregion

/**
 * BrowserLibraryDateRange on the Mac: a month of days to filter the Library
 * to. The first day pressed starts a range and the second ends it, whichever
 * comes first in the calendar; a third starts another. While the range waits
 * for its end, the band follows the pointer. Days after today cannot be chosen.
 */
export class LibraryCalendarModel {
    // #region Static Variables

    public static readonly previousMonth = "Previous Month";
    public static readonly nextMonth = "Next Month";
    private static readonly monthTitle = new Intl.DateTimeFormat(undefined, { month: "long", year: "numeric" });
    private static readonly dayNumber = new Intl.DateTimeFormat(undefined, { day: "numeric" });
    private static readonly dayName = new Intl.DateTimeFormat(undefined, {
        weekday: "long",
        month: "long",
        day: "numeric",
        year: "numeric",
    });
    private static readonly initial = new Intl.DateTimeFormat(undefined, { weekday: "narrow" });
    /** A Sunday, from which the week's initials are read. */
    private static readonly sunday = new Date(2024, 0, 7);
    /** A band rounded where a week or the month breaks it stops half a day's circle past the day's middle. */
    private static readonly cap = "calc(50% - var(--library-day) / 2)";
    private static readonly middle = "50%";
    private static readonly edge = "0px";

    // #endregion

    // #region Variables

    /** The range's first day, at its start. */
    public start = $state.raw<Date | null>(null);
    /** The range's last day, at its start, or null while the range waits for one. */
    public end = $state.raw<Date | null>(null);
    /** The first day of the month shown. */
    public month = $state.raw(LibraryCalendarModel.monthOf(new Date()));
    /** The day under the pointer, which the band reaches while the range waits for its end. */
    public pointed = $state.raw<Date | null>(null);

    private readonly firstWeekday = LibraryCalendarModel.localFirstWeekday();

    public get title(): string {
        return LibraryCalendarModel.monthTitle.format(this.month);
    }

    /** The week's day initials, from the first day of the person's week. */
    public get initials(): readonly string[] {
        return Array.from({ length: 7 }, (_, index) =>
            LibraryCalendarModel.initial.format(
                LibraryCalendarModel.shifted(LibraryCalendarModel.sunday, this.firstWeekday + index),
            ),
        );
    }

    /** The month's days in weeks, with nothing before the first or after the last. */
    public get weeks(): readonly (readonly (Date | null)[])[] {
        const year = this.month.getFullYear();
        const month = this.month.getMonth();
        const count = new Date(year, month + 1, 0).getDate();
        const cells: (Date | null)[] = Array.from({ length: this.column(this.month) }, () => null);
        for (let day = 1; day <= count; day += 1) cells.push(new Date(year, month, day));
        while (cells.length % 7) cells.push(null);
        return Array.from({ length: cells.length / 7 }, (_, week) => cells.slice(week * 7, week * 7 + 7));
    }

    public get showsNextMonth(): boolean {
        return this.month < LibraryCalendarModel.monthOf(new Date());
    }

    /** The range as it shows: its two ends, or its start and the day under the pointer while it waits for an end. */
    private get shown(): LibraryCalendarRange | null {
        const start = this.start;
        if (!start) return null;
        const pointed = this.pointed && LibraryCalendarModel.earlier(this.pointed, LibraryCalendarModel.today());
        const other = this.end ?? pointed ?? start;
        return { first: LibraryCalendarModel.earlier(start, other), last: LibraryCalendarModel.later(start, other) };
    }

    // #endregion

    // #region Actions - Reading

    /** The first moment of `date`'s day. */
    public static dayOf(date: Date): Date {
        return new Date(date.getFullYear(), date.getMonth(), date.getDate());
    }

    private static today(): Date {
        return LibraryCalendarModel.dayOf(new Date());
    }

    private static monthOf(date: Date): Date {
        return new Date(date.getFullYear(), date.getMonth(), 1);
    }

    private static shifted(date: Date, days: number): Date {
        return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
    }

    private static earlier(one: Date, other: Date): Date {
        return one <= other ? one : other;
    }

    private static later(one: Date, other: Date): Date {
        return one >= other ? one : other;
    }

    private static same(one: Date | null, other: Date): boolean {
        return one?.getTime() === other.getTime();
    }

    /** The first day of the person's week, as `Date.getDay` counts from Sunday. */
    private static localFirstWeekday(): number {
        const locale = new Intl.Locale(navigator.language) as Intl.Locale & LibraryWeekLocale;
        return ((locale.getWeekInfo?.() ?? locale.weekInfo)?.firstDay ?? 7) % 7;
    }

    public number(day: Date): string {
        return LibraryCalendarModel.dayNumber.format(day);
    }

    public label(day: Date): string {
        return LibraryCalendarModel.dayName.format(day);
    }

    public isEnd(day: Date): boolean {
        return LibraryCalendarModel.same(this.start, day) || LibraryCalendarModel.same(this.end, day);
    }

    public isToday(day: Date): boolean {
        return LibraryCalendarModel.same(LibraryCalendarModel.today(), day);
    }

    public isFuture(day: Date): boolean {
        return day > LibraryCalendarModel.today();
    }

    /**
     * The band under `day` when the range covers it: from the middle of an end
     * toward the other end, across a day inside it, and rounded off where a
     * week or the month breaks it, as a capsule around the day there.
     */
    public band(day: Date): LibraryCalendarBand | null {
        const range = this.shown;
        if (!range || range.first >= range.last || day < range.first || day > range.last) return null;
        const first = LibraryCalendarModel.same(range.first, day);
        const last = LibraryCalendarModel.same(range.last, day);
        const opens = !first && this.opensRow(day);
        const closes = !last && this.closesRow(day);
        return {
            start: first ? LibraryCalendarModel.middle : opens ? LibraryCalendarModel.cap : LibraryCalendarModel.edge,
            end: last ? LibraryCalendarModel.middle : closes ? LibraryCalendarModel.cap : LibraryCalendarModel.edge,
            opens,
            closes,
        };
    }

    /** Where `day` stands in its week, from the first day of the person's week. */
    private column(day: Date): number {
        return (day.getDay() - this.firstWeekday + 7) % 7;
    }

    /** Whether `day` starts a row of the month: the first day of a week, or of the month. */
    private opensRow(day: Date): boolean {
        return this.column(day) === 0 || day.getDate() === 1;
    }

    /** Whether `day` ends a row of the month: the last day of a week, or of the month. */
    private closesRow(day: Date): boolean {
        return this.column(day) === 6 || LibraryCalendarModel.shifted(day, 1).getMonth() !== day.getMonth();
    }

    // #endregion

    // #region Mutators

    /** Shows the range from `start` through `end`, in the month of its last day. */
    public reset(start: Date, end: Date): void {
        this.start = LibraryCalendarModel.dayOf(start);
        this.end = LibraryCalendarModel.dayOf(end);
        this.month = LibraryCalendarModel.monthOf(end);
        this.pointed = null;
    }

    /** Shows the month `months` away, never past this one. */
    public move(months: number): void {
        const next = new Date(this.month.getFullYear(), this.month.getMonth() + months, 1);
        if (next <= LibraryCalendarModel.monthOf(new Date())) this.month = next;
    }

    /** Starts a range on `day`, or ends the waiting one there. */
    public choose(day: Date): void {
        const start = this.start;
        if (start && !this.end) {
            this.end = LibraryCalendarModel.later(start, day);
            this.start = LibraryCalendarModel.earlier(start, day);
            return;
        }
        this.start = day;
        this.end = null;
    }

    public point(day: Date | null): void {
        this.pointed = day;
    }

    // #endregion
}
