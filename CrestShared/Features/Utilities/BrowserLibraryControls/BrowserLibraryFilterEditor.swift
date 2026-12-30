import SwiftUI

/// The Library's filter flyout, drawn as Site Controls are. Its first page
/// lists the fields the selected view offers on cards, each row showing what
/// it filters by now; each field opens a page of its own, with Back, that
/// adds or changes one filter, and Date's custom range opens a calendar.
/// The core supplies the fields and their choices. The flyout is as tall as
/// what its page shows, and only a long list scrolls.
struct BrowserLibraryFilterEditor: View {
    // MARK: - Types

    /// The page the flyout shows.
    private enum Page: Hashable {
        case fields
        case field(LibraryField)
        case range(LibraryField)

        /// How far into the flyout the page is, so a deeper page slides in
        /// from the trailing edge and a shallower one from the leading.
        var depth: Int {
            switch self {
            case .fields: 0
            case .field: 1
            case .range: 2
            }
        }
    }

    // MARK: - Static Variables

    /// The flyout's width on the Mac and in an iPad popover.
    private static let width: CGFloat = 300

    // MARK: - Variables

    let surface: BrowserUtilitySurface
    let chips: [LibraryChip]
    let editing: LibraryChip?
    let websites: [String]
    let apply: (LibraryChip) -> Void
    let close: () -> Void

    @State private var page: Page
    @State private var goesBack = false
    @State private var value: String
    @State private var excluded: Bool
    @State private var rangeStart: Date?
    @State private var rangeEnd: Date?
    @State private var compactHeight: CGFloat = 320
    @FocusState private var typing: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var metrics: SiteControlsMetrics {
        isSheet ? .sheet : .popover
    }

    /// Whether the flyout is an iPhone's sheet rather than a popover.
    private var isSheet: Bool {
        #if os(iOS)
            sizeClass == .compact
        #else
            false
        #endif
    }

    /// The tallest a page's list grows before it scrolls.
    private var listLimit: CGFloat { isSheet ? 360 : 300 }

    // MARK: - Initializers

    init(
        surface: BrowserUtilitySurface, chips: [LibraryChip], websites: [String], chip: LibraryChip?,
        apply: @escaping (LibraryChip) -> Void, close: @escaping () -> Void
    ) {
        self.surface = surface
        self.chips = chips
        editing = chip
        self.websites = websites
        self.apply = apply
        self.close = close
        let opened: Page =
            if let chip {
                chip.start != nil ? .range(chip.field) : .field(chip.field)
            } else {
                .fields
            }
        _page = State(initialValue: opened)
        // A website is picked from the list, which opens unfiltered; text
        // opens as it was typed, to change it.
        _value = State(initialValue: chip.map { $0.field.suggestsHosts ? "" : $0.value } ?? "")
        _excluded = State(initialValue: chip?.excluded ?? false)
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: .now)
        _rangeStart = State(initialValue: chip?.start ?? today)
        _rangeEnd = State(
            initialValue: chip?.until.map { calendar.startOfDay(for: $0.addingTimeInterval(-1)) } ?? today)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        ZStack(alignment: .top) {
            pageView(page)
                .id(page)
                .transition(transition)
        }
        .animation(CrestMotion.navigation.unlessReducingMotion(reduceMotion), value: page)
        .environment(\.siteControlsMetrics, metrics)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(surface.filterLabel))
        #if os(macOS)
            .frame(width: Self.width)
            // A page is as tall as it needs, so AppKit sizes the popover to
            // it; the popover hangs from its control and grows downward.
            .fixedSize(horizontal: false, vertical: true)
        #else
            .frame(idealWidth: Self.width, maxWidth: isSheet ? .infinity : Self.width)
            .fixedSize(horizontal: false, vertical: !isSheet)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { compactHeight = $0 }
            .presentationCompactAdaptation(.sheet)
            .presentationDetents([.height(compactHeight)])
            .presentationContentInteraction(.scrolls)
        #endif
    }

    /// A deeper page comes in from the trailing edge and a shallower one
    /// from the leading edge, over the page it replaces, which fades; with
    /// Reduce Motion they only fade, as Site Controls' pages do.
    private var transition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: goesBack ? .leading : .trailing).combined(with: .opacity), removal: .opacity)
    }

    @ViewBuilder
    private func pageView(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: metrics.tileSpacing) {
            switch page {
            case .fields:
                header(Text(surface.filterLabel))
                fieldsPage
            case .field(let field):
                header(Text(field.label), back: true)
                fieldPage(field)
            case .range(let field):
                header(
                    Text("Custom Range"), subtitle: Text(verbatim: rangeTitle), back: true,
                    applyRange: { applyRange(field) })
                SiteControlsRowGroup {
                    BrowserLibraryDateRange(start: $rangeStart, end: $rangeEnd)
                        .padding(.vertical, CrestSpacing.extraSmall)
                }
            }
        }
        .padding(metrics.padding)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// A page's title in Crest's display face, centred over its rows, with
    /// Back and Apply as round glass buttons at its corners, Apply on Crest
    /// blue as Site Controls' Done is. A sheet closes from its trailing
    /// corner where the page has nothing to apply.
    private func header(
        _ title: Text, subtitle: Text? = nil, back: Bool = false, applyRange: (() -> Void)? = nil
    ) -> some View {
        ZStack {
            VStack(spacing: 1) {
                title
                    .font(metrics.pageTitleFont)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    subtitle
                        .font(metrics.detailFont)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, metrics.glassIconSize + CrestSpacing.medium)
            HStack {
                if back {
                    SiteControlsGlassIconButton(title: "Back", symbol: "chevron.backward", action: goBack)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("library-filter-back")
                }
                Spacer()
                if let applyRange {
                    SiteControlsGlassIconButton(
                        title: "Apply Range", symbol: "checkmark", isProminent: true, action: applyRange
                    )
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("library-filter-apply-range")
                } else if isSheet {
                    SiteControlsGlassIconButton(title: "Close", symbol: "xmark", action: close)
                }
            }
        }
        .frame(minHeight: metrics.glassIconSize + 4)
        .padding(.bottom, metrics.sectionSpacing - metrics.tileSpacing)
    }

    // MARK: - Actions - Fields

    /// Website and Date on the first card, the view's other fields on the
    /// second, each showing what it filters by now.
    /// The view's fields, a short set the page shows whole, so it never
    /// scrolls.
    private var fieldsPage: some View {
        let fields = surface.core.fields
        return VStack(spacing: metrics.tileSpacing) {
            fieldGroup(fields.filter { $0.suggestsHosts || $0.offersRange })
            fieldGroup(fields.filter { !$0.suggestsHosts && !$0.offersRange })
        }
    }

    @ViewBuilder
    private func fieldGroup(_ fields: [LibraryField]) -> some View {
        if !fields.isEmpty {
            SiteControlsRowGroup {
                ForEach(fields, id: \.self) { field in
                    let applied = chips.filter { $0.field == field }
                    SiteControlsRow(
                        title: Text(field.label), symbol: field.symbol,
                        symbolTint: applied.isEmpty ? nil : CrestBrandTheme.accentText,
                        action: { open(.field(field)) }
                    ) {
                        SiteControlsRowValue(
                            value: applied.count == 1 ? applied[0].summary : applied.isEmpty ? nil : "\(applied.count)",
                            compactValue: applied.isEmpty ? nil : "\(applied.count)", showsChevron: true)
                    }
                    .accessibilityIdentifier("library-filter-field-\(field.name)")
                }
            }
        }
    }

    // MARK: - Actions - Field

    @ViewBuilder
    private func fieldPage(_ field: LibraryField) -> some View {
        if !field.offersRange {
            Picker("Filter", selection: $excluded) {
                Text("Include").tag(false)
                Text("Exclude").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)
            #if os(iOS)
                .controlSize(.large)
            #endif
        }
        if field.choices.isEmpty {
            entry(field)
        }
        let rows = optionRows(field)
        if !rows.isEmpty {
            scrollingCard {
                ForEach(rows, id: \.self) { option in
                    optionRow(option, in: field)
                }
            }
        }
        if field.offersRange {
            SiteControlsRowGroup {
                SiteControlsRow(
                    title: Text("Custom Range"), symbol: "calendar.badge.clock",
                    symbolTint: editing?.start != nil ? CrestBrandTheme.accentText : nil,
                    action: { open(.range(field)) }
                ) {
                    SiteControlsRowValue(
                        value: editing?.start != nil ? editing?.name : nil, showsChevron: true)
                }
                .accessibilityIdentifier("library-filter-custom-range")
            }
        }
    }

    /// One row a field's page offers: one of its choices, a website the
    /// Space knows, or the text typed, which Return also applies.
    private enum Option: Hashable {
        case choice(UtilityFilter)
        case host(String)
        case typed(String)
    }

    private func optionRows(_ field: LibraryField) -> [Option] {
        if !field.choices.isEmpty { return field.choices.map(Option.choice) }
        let typed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let hosts =
            field.suggestsHosts ? websites.filter { typed.isEmpty || $0.localizedStandardContains(typed) } : []
        let offersTyped = !typed.isEmpty && !hosts.contains { $0.caseInsensitiveCompare(typed) == .orderedSame }
        return (offersTyped ? [.typed(typed)] : []) + hosts.map(Option.host)
    }

    @ViewBuilder
    private func optionRow(_ option: Option, in field: LibraryField) -> some View {
        switch option {
        case .choice(let choice):
            let isApplied = chips.contains { $0.field == field && $0.choice == choice && $0.excluded == excluded }
            let chip = LibraryChip(
                field: field, choice: choice, value: "", excluded: excluded, start: nil, until: nil)
            SiteControlsRow(
                title: Text(choice.title), symbol: choice.symbol, action: { apply(chip) },
                trailing: { mark(isApplied) })
        case .host(let host):
            let isApplied = chips.contains { $0.field == field && $0.value == host && $0.excluded == excluded }
            SiteControlsRow(title: Text(verbatim: host), symbol: "globe", action: { submit(field, host) }) {
                mark(isApplied)
            }
            .help(host)
        case .typed(let text):
            let chip = LibraryChip(field: field, choice: nil, value: text, excluded: excluded, start: nil, until: nil)
            SiteControlsRow(
                title: Text(verbatim: chip.title), symbol: field.symbol, symbolTint: CrestBrandTheme.accentText,
                action: { submit(field, text) }
            ) {
                Image(systemName: "return")
                    .font(metrics.valueFont)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .accessibilityHint("Add Filter")
        }
    }

    @ViewBuilder
    private func mark(_ isApplied: Bool) -> some View {
        if isApplied {
            Image(systemName: "checkmark")
                .font(metrics.valueFont.weight(.semibold))
                .foregroundStyle(CrestBrandTheme.accentText)
                .accessibilityLabel("Applied")
        }
    }

    /// What a field that looks for text takes: on the Mac, the design
    /// system's search field; on iPhone and iPad, the glass capsule the
    /// Library's other fields stand on there.
    private func entry(_ field: LibraryField) -> some View {
        let text = TextField(text: $value) { Text(field.label) }
            .onAppear { typing = true }
            .onSubmit { submit(field, value) }
            .autocorrectionDisabled()
        #if os(iOS)
            return HStack(spacing: CrestSpacing.small) {
                Image(systemName: field.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                text
                    .focused($typing)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                if !value.isEmpty {
                    BrowserSidebarAddressClearButton(text: $value)
                }
            }
            .padding(.horizontal, CrestFieldMetrics.horizontalPadding)
            .frame(minHeight: CrestFieldMetrics.touchSearchHeight)
            .contentShape(Capsule())
            .onTapGesture { typing = true }
            .crestGlass(in: Capsule())
        #else
            return CrestSearchField(text: $value, isFocused: $typing) { text }
        #endif
    }

    /// Rows on one card that keeps its corners while a long list scrolls
    /// inside it, as a group of rows lies on a card of Site Controls, under
    /// the Library's overlay scroll bar, so no bar takes the rows' width.
    private func scrollingCard(@ViewBuilder rows: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cardRadius, style: .continuous)
        return SiteControlsHeightLimit(maxHeight: listLimit) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    rows()
                }
                .padding(.horizontal, metrics.cardPadding)
                .padding(.vertical, metrics.cardInset)
            }
            .scrollBounceBehavior(.basedOnSize)
            .modifier(BrowserPlatformUtilityScrollStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CrestColor.chromeSurface, in: shape)
        .clipShape(shape)
    }

    // MARK: - Actions - Navigation

    private func open(_ next: Page) {
        goesBack = false
        if case .field = next, case .fields = page {
            value = ""
            excluded = false
        }
        page = next
    }

    private func goBack() {
        goesBack = true
        page = page.depth == 2 ? (pageField.map(Page.field) ?? .fields) : .fields
    }

    private var pageField: LibraryField? {
        switch page {
        case .fields: nil
        case .field(let field), .range(let field): field
        }
    }

    // MARK: - Actions - Filtering

    private var rangeTitle: String {
        guard let rangeStart else { return "" }
        return LibraryChip.days(from: rangeStart, through: rangeEnd ?? rangeStart)
    }

    private func submit(_ field: LibraryField, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        apply(LibraryChip(field: field, choice: nil, value: trimmed, excluded: excluded, start: nil, until: nil))
    }

    /// Applies the days chosen, both ends included: the chip keeps the
    /// midnight after the last, even across a daylight saving change.
    private func applyRange(_ field: LibraryField) {
        guard let rangeStart else { return }
        let calendar = Calendar.autoupdatingCurrent
        let first = calendar.startOfDay(for: rangeStart)
        guard
            let until = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: rangeEnd ?? rangeStart)),
            first < until
        else { return }
        apply(LibraryChip(field: field, choice: nil, value: "", excluded: false, start: first, until: until))
    }
}
