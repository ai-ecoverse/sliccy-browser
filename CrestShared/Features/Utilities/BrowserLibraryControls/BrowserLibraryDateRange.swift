import SwiftUI

/// A month of days to filter the Library to. The first day pressed starts a
/// range and the second ends it, whichever comes first in the calendar; a
/// third starts another. The range's ends stand on circles of Crest blue and
/// the days between on a band of it, which follows the pointer while the
/// range waits for its end. Days after today cannot be chosen.
struct BrowserLibraryDateRange: View {
    // MARK: - Variables

    /// The range's first day, at its start.
    @Binding var start: Date?
    /// The range's last day, at its start, or nil while it waits for one.
    @Binding var end: Date?

    @State private var month: Date
    @State private var pointed: Date?
    @Environment(\.siteControlsMetrics) private var metrics
    @Environment(\.browserInteractionCapabilities) private var capabilities

    private let calendar = Calendar.autoupdatingCurrent

    private var cell: CGFloat {
        capabilities.supportsTouch ? CrestLayout.touchHitTarget - 4 : CrestLayout.pointerHitTarget + 2
    }

    // MARK: - Initializers

    init(start: Binding<Date?>, end: Binding<Date?>) {
        _start = start
        _end = end
        let calendar = Calendar.autoupdatingCurrent
        let shown = end.wrappedValue ?? start.wrappedValue ?? .now
        _month = State(initialValue: calendar.dateInterval(of: .month, for: shown)?.start ?? shown)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: CrestSpacing.extraSmall) {
            monthBar
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(verbatim: symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            VStack(spacing: CrestSpacing.extraExtraSmall) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                            if let day {
                                dayCell(day)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: cell)
                            }
                        }
                    }
                }
            }
            .id(month)
        }
        .onHover { if !$0 { pointed = nil } }
    }

    /// The month and year, with the months before and after it.
    private var monthBar: some View {
        HStack(spacing: CrestSpacing.extraExtraSmall) {
            Text(month, format: .dateTime.month(.wide).year())
                .font(metrics.rowFont.weight(.semibold))
                .contentTransition(.numericText())
                .padding(.leading, CrestSpacing.extraSmall)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("Previous Month", systemImage: "chevron.backward") { move(by: -1) }
                .accessibilityIdentifier("library-range-previous-month")
            Button("Next Month", systemImage: "chevron.forward") { move(by: 1) }
                .disabled(month >= thisMonth)
                .accessibilityIdentifier("library-range-next-month")
        }
        .labelStyle(.iconOnly)
        .font(metrics.valueFont.weight(.semibold))
        .buttonStyle(CrestChromeButtonStyle.circle(diameter: cell))
    }

    private func dayCell(_ day: Date) -> some View {
        let isEnd = day == start || day == end
        let isToday = calendar.isDateInToday(day)
        return Button {
            choose(day)
        } label: {
            Text(day, format: .dateTime.day())
                .font(metrics.valueFont.weight(isEnd || isToday ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(ink(day, isEnd: isEnd, isToday: isToday))
                .background {
                    if isEnd {
                        Circle().fill(CrestBrandTheme.accent).frame(width: cell, height: cell)
                    }
                }
        }
        .buttonStyle(CrestChromeButtonStyle.circle(diameter: cell))
        .frame(maxWidth: .infinity)
        .background { band(for: day) }
        .disabled(day > today)
        .onHover { if $0 { pointed = day } }
        .accessibilityLabel(Text(day, format: .dateTime.weekday(.wide).month(.wide).day().year()))
        .accessibilityAddTraits(isEnd ? .isSelected : [])
        .accessibilityIdentifier("library-range-day-\(calendar.component(.day, from: day))")
    }

    private func ink(_ day: Date, isEnd: Bool, isToday: Bool) -> AnyShapeStyle {
        if isEnd { return AnyShapeStyle(Color.white) }
        if day > today { return AnyShapeStyle(.tertiary) }
        if isToday { return AnyShapeStyle(CrestBrandTheme.accentText) }
        return AnyShapeStyle(.primary)
    }

    /// The band under the days of the range: across a day inside it, from
    /// the middle of an end toward the other end, and rounded off where a
    /// week or the month breaks it, as a capsule around the day there.
    @ViewBuilder
    private func band(for day: Date) -> some View {
        if let range = shownRange, range.first < range.last, day >= range.first, day <= range.last {
            let opens = day != range.first && opensRow(day)
            let closes = day != range.last && closesRow(day)
            let radius = cell / 2
            GeometryReader { proxy in
                let middle = proxy.size.width / 2
                let leading = day == range.first ? middle : opens ? middle - radius : 0
                let trailing = day == range.last ? middle : closes ? middle + radius : proxy.size.width
                UnevenRoundedRectangle(
                    topLeadingRadius: opens ? radius : 0, bottomLeadingRadius: opens ? radius : 0,
                    bottomTrailingRadius: closes ? radius : 0, topTrailingRadius: closes ? radius : 0,
                    style: .continuous
                )
                .fill(CrestBrandTheme.accent.opacity(CrestOpacity.selection))
                .frame(width: max(trailing - leading, 0), height: cell)
                .offset(x: leading)
            }
            .frame(height: cell)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Actions - Reading

    private var today: Date { calendar.startOfDay(for: .now) }

    private var thisMonth: Date { calendar.dateInterval(of: .month, for: .now)?.start ?? today }

    /// The range as it shows: its two ends, or its start and the day under
    /// the pointer while it waits for an end.
    private var shownRange: (first: Date, last: Date)? {
        guard let start else { return nil }
        let other = end ?? pointed.map { min($0, today) } ?? start
        return (min(start, other), max(start, other))
    }

    /// Whether `day` starts a row of the month: the first day of a week, or
    /// of the month.
    private func opensRow(_ day: Date) -> Bool {
        column(of: day) == 0 || calendar.component(.day, from: day) == 1
    }

    /// Whether `day` ends a row of the month: the last day of a week, or of
    /// the month.
    private func closesRow(_ day: Date) -> Bool {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return true }
        return column(of: day) == 6 || !calendar.isDate(next, equalTo: day, toGranularity: .month)
    }

    /// Where `day` stands in its week, from the first day of the person's
    /// week.
    private func column(of day: Date) -> Int {
        (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
    }

    /// The week's day initials, starting on the first day of the person's
    /// week.
    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// The month's days in weeks, with nothing before the first and after
    /// the last.
    private var weeks: [[Date?]] {
        guard let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        var cells: [Date?] = Array(repeating: nil, count: column(of: month))
        cells += days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    // MARK: - Mutators

    private func move(by months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month), next <= thisMonth else { return }
        month = next
    }

    /// Starts a range on `day`, or ends the waiting one there.
    private func choose(_ day: Date) {
        if let start, end == nil {
            end = max(start, day)
            self.start = min(start, day)
        } else {
            start = day
            end = nil
        }
    }
}
