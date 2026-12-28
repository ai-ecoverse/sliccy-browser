import SwiftUI

extension LibraryChip: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(field)
        hasher.combine(choice)
        hasher.combine(value)
        hasher.combine(excluded)
        hasher.combine(start)
        hasher.combine(until)
    }

    /// What the chip matches, without its field: a choice, a range of days
    /// or the text it looks for.
    var name: String {
        if let choice { return String(localized: choice.title) }
        if let start, let until { return Self.days(from: start, through: until.addingTimeInterval(-1)) }
        return value
    }

    /// The chip as its capsule reads. A website or a choice names itself,
    /// while text names the field it is looked for in.
    var title: String {
        let namesItself = choice != nil || start != nil || field.suggestsHosts
        let shown = namesItself ? name : String(localized: field.label) + " · " + name
        return excluded ? String(localized: "Exclude \(shown)") : shown
    }

    /// The chip as its field's row in the flyout shows it, beside the
    /// field's name.
    var summary: String {
        excluded ? String(localized: "Exclude \(name)") : name
    }

    /// Days as short as they read: one day alone, a range within this year
    /// without its year, and one sharing a month without the month twice.
    static func days(from first: Date, through last: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let formatter = DateIntervalFormatter()
        formatter.calendar = calendar
        let thisYear =
            calendar.isDate(first, equalTo: .now, toGranularity: .year)
            && calendar.isDate(last, equalTo: .now, toGranularity: .year)
        formatter.dateTemplate = thisYear ? "MMMd" : "yMMMd"
        return formatter.string(from: first, to: max(first, last))
    }
}

extension LibrarySelection {
    var count: Int { history.count + archive.count + downloads.count }

    var details: String {
        var lines: [String] = []
        if !history.isEmpty { lines.append(String(localized: "History entries: \(history.count)")) }
        if !archive.isEmpty { lines.append(String(localized: "Archived tabs: \(archive.count)")) }
        if !downloads.isEmpty {
            lines.append(String(localized: "Download records: \(downloads.count)"))
            lines.append(String(localized: "Downloaded files stay on disk."))
        }
        return lines.joined(separator: "\n")
    }
}

/// The filter strip over a Library view's list, outside its scrolling rows:
/// Filters, which adds one, Clear, which removes what the view lists, and
/// the layout switch; under them the view's filters as chips, which wrap
/// rather than run off. Only an answer for this exact request can supply a
/// set of records to review.
struct BrowserLibraryFilters: View {
    // MARK: - Variables

    let surface: BrowserUtilitySurface
    @Binding var chips: [LibraryChip]
    let websites: [String]
    let selection: LibrarySelection?
    let remove: (LibrarySelection) -> Void

    @State private var editing: LibraryChip?
    @State private var adding = false
    @State private var review: LibrarySelection?
    @State private var width: CGFloat = 0
    private let appearance = BrowserDeviceAppearanceStore.shared
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var height: CGFloat {
        capabilities.supportsTouch ? CrestLayout.touchHitTarget : CrestLayout.minimumHitTarget
    }

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.extraSmall) {
            HStack(spacing: CrestSpacing.extraExtraSmall) {
                addButton
                Spacer(minLength: 0)
                if let selection, selection.count > 0 {
                    clearButton(selection)
                }
                BrowserUtilityListLayoutSwitch(
                    layout: appearance.binding(appearance.libraryLayout) { ChooseLibraryLayout(layout: $0) },
                    controlSize: CGSize(width: height, height: height))
            }
            .font(.callout)
            if !chips.isEmpty {
                CrestFlowLayout(gap: CrestSpacing.extraSmall) {
                    ForEach(chips, id: \.self) { chip in
                        filterChip(chip)
                    }
                    if chips.count > 1 {
                        resetButton
                    }
                }
                .font(.subheadline.weight(.medium))
                .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .animation(CrestMotion.surface.unlessReducingMotion(reduceMotion), value: chips)
        .padding(.horizontal, BrowserSidebarMetrics.layerInset)
        .padding(.vertical, CrestSpacing.extraSmall)
    }

    /// Filters and a plus: the strip's heading, which opens the flyout under
    /// it, so the flyout grows down from where it was asked for.
    private var addButton: some View {
        Button {
            adding = true
        } label: {
            HStack(spacing: CrestSpacing.extraSmall) {
                Text("Filters").fontWeight(.semibold)
                Image(systemName: "plus.circle")
                    .fontWeight(.medium)
            }
            .fixedSize()
            .padding(.horizontal, CrestSpacing.small)
            .frame(height: height)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: height / 2))
        .accessibilityLabel(Text(surface.filterLabel))
        .help("Add Filter")
        .crestPopover(isPresented: $adding, arrowEdge: .bottom) { editor(nil) }
    }

    private func clearButton(_ selection: LibrarySelection) -> some View {
        Button {
            review = selection
        } label: {
            ViewThatFits(in: .horizontal) {
                Label("Clear \(selection.count)", systemImage: "trash").fixedSize()
                Label("Clear \(selection.count)", systemImage: "trash").labelStyle(.iconOnly)
            }
            .lineLimit(1)
            .padding(.horizontal, CrestSpacing.small)
            .frame(height: height)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: height / 2, tint: .secondary))
        .help("Clear \(selection.count) from \(Text(surface.libraryViewTitle))")
        .confirmationDialog(
            "Clear \(review?.count ?? 0) from \(Text(surface.libraryViewTitle))?",
            isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } }),
            titleVisibility: .visible, presenting: review
        ) { reviewed in
            Button("Clear \(reviewed.count)", role: .destructive) { remove(reviewed) }
            Button("Cancel", role: .cancel) {}
        } message: { reviewed in
            Text(verbatim: reviewed.details)
        }
    }

    private var resetButton: some View {
        Button {
            chips = []
        } label: {
            Text("Reset")
                .padding(.horizontal, CrestSpacing.small)
                .frame(height: height)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: height / 2, tint: .secondary))
        .accessibilityLabel("Reset Filters")
    }

    // MARK: - Actions - Filtering

    private func filterChip(_ chip: LibraryChip) -> some View {
        let isEditing = Binding(
            get: { editing == chip },
            set: { if !$0 && editing == chip { editing = nil } }
        )
        return BrowserLibraryFilterChip(
            chip: chip, height: height, maxWidth: max(width, height * 3),
            edit: { editing = chip },
            remove: { chips.removeAll { $0 == chip } }
        )
        .crestPopover(isPresented: isEditing, arrowEdge: .bottom) { editor(chip) }
    }

    private func editor(_ old: LibraryChip?) -> some View {
        BrowserLibraryFilterEditor(surface: surface, chips: chips, websites: websites, chip: old) { new in
            chips.removeAll {
                $0 == old
                    || ($0.field == new.field
                        && (new.field.offersRange || ($0.choice == new.choice && $0.value == new.value)))
            }
            chips.append(new)
            adding = false
            editing = nil
        } close: {
            adding = false
            editing = nil
        }
    }
}
