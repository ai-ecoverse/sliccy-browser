using System.Globalization;

namespace CrestCore.Contracts;

#region Types

/// One resolved time-section heading for a moment in a utility list: its
/// running head and the date set beside it.
internal sealed record UtilityTimeHeading(
    string Id,
    UtilityTimeSection Section,
    UtilityText Title,
    UtilityText Caption,
    DateTimeOffset SortDate);

#endregion

/// The time buckets a utility list groups its rows into, matching the Mac's
/// `BrowserUtilityTimeSection`: Today, Yesterday, the rest of the past week
/// by each day's name, Last Week, weeks ago up to six weeks, then calendar
/// months. Each heading has a caption: its day, the day its week began, or
/// its month's year. Each member is built from the ages it holds and how it
/// names them, over the caller-supplied local calendar. `All` is
/// append-only, since a section travels as its index.
public sealed class UtilityTimeSection {
    #region Static Variables

    private const int DaysInWeek = 7;
    private const int DaysBeforeMonths = 42;

    public static readonly UtilityTimeSection Today = Day(
        name: "today",
        title: "Today",
        matches: daysAgo => daysAgo == 0,
        titled: (self, _) => new UtilityTimeSectionTitleText(self));

    /// A day of the past week before yesterday, headed by its weekday's name.
    public static readonly UtilityTimeSection DaysAgo = Day(
        name: "daysAgo",
        title: null,
        matches: daysAgo => daysAgo is >= 2 and < DaysInWeek,
        titled: (_, midday) => new UtilityDateText(midday, DateTextStyle.Weekday));

    public static readonly UtilityTimeSection WeeksAgo = Week(
        name: "weeksAgo",
        title: null,
        titleFormat: "%lld weeks ago",
        matches: daysAgo => daysAgo is >= 2 * DaysInWeek and < DaysBeforeMonths,
        titled: (self, weeks) => new UtilityTimeSectionCountText(self, weeks));

    public static readonly UtilityTimeSection Month = new(
        name: "month",
        title: null,
        titleFormat: null,
        matches: daysAgo => daysAgo >= DaysBeforeMonths,
        describe: (self, _, moment, calendar) => {
            var local = calendar.LocalDateOf(moment);
            var monthStart = new DateTimeOffset(local.Year, local.Month, 1, 0, 0, 0, calendar.UtcOffset);
            // Noon UTC on the 15th falls in the same month at every offset, so the platform names this month
            // in the person's calendar whatever offset the month had, as today's offset may not be its own.
            var midMonth = new DateTimeOffset(local.Year, local.Month, 15, 12, 0, 0, TimeSpan.Zero);
            return new($"month-{monthStart:yyyy-MM}", self, new UtilityDateText(midMonth, DateTextStyle.MonthName),
                new UtilityDateText(midMonth, DateTextStyle.Year), monthStart);
        });

    public static readonly UtilityTimeSection Yesterday = Day(
        name: "yesterday",
        title: "Yesterday",
        matches: daysAgo => daysAgo == 1,
        titled: (self, _) => new UtilityTimeSectionTitleText(self));

    public static readonly UtilityTimeSection LastWeek = Week(
        name: "lastWeek",
        title: "Last Week",
        titleFormat: null,
        matches: daysAgo => daysAgo is >= DaysInWeek and < 2 * DaysInWeek,
        titled: (self, _) => new UtilityTimeSectionTitleText(self));

    public static IReadOnlyList<UtilityTimeSection> All { get; } = [Today, DaysAgo, WeeksAgo, Month, Yesterday, LastWeek];

    #endregion

    #region Variables

    private readonly Func<int, bool> matches;
    private readonly Func<UtilityTimeSection, int, DateTimeOffset, UtilityCalendar, UtilityTimeHeading> describe;

    public string Name { get; }

    /// The fixed heading for a section that does not take a count, a day or a month, or null.
    [Localized]
    public string? Title { get; }

    /// The localized count format (`%lld weeks ago`), or null.
    [Localized(IsFormat = true)]
    public string? TitleFormat { get; }

    #endregion

    #region Constructors

    private UtilityTimeSection(string name, string? title, string? titleFormat,
        Func<int, bool> matches, Func<UtilityTimeSection, int, DateTimeOffset, UtilityCalendar, UtilityTimeHeading> describe) {
        Name = name;
        Title = title;
        TitleFormat = titleFormat;
        this.matches = matches;
        this.describe = describe;
    }

    #endregion

    #region Actions - Lookup

    public static UtilityTimeSection? Named(string? name) => All.FirstOrDefault(section => section.Name == name);

    #endregion

    #region Actions - Grouping

    /// A compact bucket key identifying the time section `moment` falls into,
    /// allowing `GroupByTime` to group thousands of entries without allocating
    /// a heading or formatting a section ID for every entry.
    internal static long BucketKey(DateTimeOffset moment, UtilityCalendar calendar) {
        int daysAgo = calendar.DaysAgo(moment);
        if (daysAgo < DaysInWeek) return daysAgo;
        if (daysAgo < DaysBeforeMonths) return DaysInWeek + (daysAgo / DaysInWeek);
        var local = calendar.LocalDateOf(moment);
        return 100L + (local.Year * 12L) + local.Month;
    }

    /// The time-section heading for `moment` under `calendar`.
    internal static UtilityTimeHeading Of(DateTimeOffset moment, UtilityCalendar calendar) {
        int daysAgo = calendar.DaysAgo(moment);
        var section = All.First(section => section.matches(daysAgo));
        return section.describe(section, daysAgo, moment, calendar);
    }

    /// A section of one local day, headed as `titled` names it from the
    /// section and that day's midday, with the day beside it.
    private static UtilityTimeSection Day(string name, string? title, Func<int, bool> matches,
        Func<UtilityTimeSection, DateTimeOffset, UtilityText> titled) => new(
        name: name,
        title: title,
        titleFormat: null,
        matches: matches,
        describe: (self, daysAgo, _, calendar) => {
            var dayStart = calendar.LocalDayStart(daysAgo);
            var midday = calendar.LocalMidday(daysAgo);
            var localDay = dayStart.ToOffset(calendar.UtcOffset);
            return new($"day-{localDay:yyyy-MM-dd}", self, titled(self, midday),
                new UtilityDateText(midday, DateTextStyle.MonthDay), dayStart);
        });

    /// A section of whole weeks ago, headed as `titled` names it from the
    /// section and the count of weeks, with the day the weeks began beside it.
    private static UtilityTimeSection Week(string name, string? title, string? titleFormat, Func<int, bool> matches,
        Func<UtilityTimeSection, int, UtilityText> titled) => new(
        name: name,
        title: title,
        titleFormat: titleFormat,
        matches: matches,
        describe: (self, daysAgo, _, calendar) => {
            int weeks = Math.Max(daysAgo / DaysInWeek, 1);
            int startDaysAgo = weeks * DaysInWeek;
            return new($"week-{weeks.ToString(CultureInfo.InvariantCulture)}", self, titled(self, weeks),
                new UtilityDateText(calendar.LocalMidday(startDaysAgo), DateTextStyle.MonthDay),
                calendar.LocalDayStart(startDaysAgo));
        });

    #endregion
}
