import SwiftUI

/// The Settings pane list: a search field over the platform's own sidebar list,
/// grouped the way the macOS catalog orders it, with rows between the last two
/// groups that open something over the window: the Space manager, where the
/// Spaces are arranged and each one's settings open, and the layout editor,
/// where the window's chrome is arranged.
struct BrowserSettingsSidebar: View {
    @Environment(\.locale) private var locale
    /// The commands of the window Settings shows in, which open its layout
    /// editor.
    @Environment(\.browserWindowCommands) private var windowCommands
    @Bindable var tabState: BrowserSettingsTabState
    let browser: BrowserStore
    /// The window Settings shows in, whose Space manager the Spaces row opens.
    let window: BrowserStore
    let openSpace: BrowserSettingsOpenSpaceAction

    private var navigation: BrowserSettingsNavigationState { tabState.navigation }
    private var state: CoreState { browser.core.state }

    var body: some View {
        VStack(spacing: 0) {
            BrowserSettingsBuildHeader()
            searchField
            ScrollViewReader { reader in
                List(selection: selection) {
                    if !showsSpaces, !showsLayout, visibleGroups.allSatisfy(\.isEmpty) {
                        Text("No matches").foregroundStyle(.secondary)
                    }
                    if let first = visibleGroups.first {
                        destinationSection(first)
                    }
                    overWindowSection
                    ForEach(Array(visibleGroups.dropFirst().enumerated()), id: \.offset) { _, group in
                        destinationSection(group)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .browserNativeScrollState(tabState.sidebarScroll)
                // A page may be picked from elsewhere, such as the command
                // palette, and a search gives the picked row back as it ends.
                // Each letter typed goes back to the first results.
                .onAppear { followSearch(reader) }
                .onChange(of: navigation.selection.row) { revealSelection(reader) }
                .onChange(of: navigation.query) { followSearch(reader) }
            }
        }
        .background(CrestBrandTheme.canvas)
    }

    private var searchField: some View {
        CrestSearchField("Search settings", text: $tabState.navigation.searchText)
            .padding(.horizontal, 10)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }

    // MARK: - Destinations

    private func destinationSection(_ group: [BrowserSettingsDestination]) -> some View {
        Section {
            ForEach(group) { destination in
                Label {
                    Text(destination.navigationTitle)
                } icon: {
                    BrowserSettingsSidebarGlyph(destination: destination)
                }
                .settingsSidebarRow(
                    .destination(destination),
                    isSelected: navigation.selection.row == .destination(destination)
                )
                .accessibilityIdentifier("settings-\(destination.name)")
            }
        }
    }

    /// The catalog's groups, keeping only the destinations the search shows.
    private var visibleGroups: [[BrowserSettingsDestination]] {
        let visible = Set(navigation.visibleDestinations(locale: locale, in: state))
        guard let catalog = state.settingsCatalog else { return [] }
        return [catalog.leading.filter(visible.contains), catalog.trailing.filter(visible.contains)]
    }

    // MARK: - Over the Window

    /// The rows that open something over the window rather than a pane, as
    /// the mark at each one's end says: the Space manager, where the Spaces
    /// are arranged and each one's settings open beside its card, and the
    /// layout editor, where a window that has one arranges its chrome. A
    /// search shows each while its name or its words in the core match.
    @ViewBuilder
    private var overWindowSection: some View {
        if showsSpaces || showsLayout {
            Section {
                if showsSpaces {
                    SettingsSidebarOverWindowRow(
                        title: spacesTitle, symbol: "rectangle.split.3x1.fill", command: .showSpaces,
                        help: "Open the Space manager",
                        identifier: "settings-\(SettingsDestination.spaces.name)"
                    ) {
                        window.presentSpaceManager(true)
                    }
                }
                if showsLayout, let layoutCommands {
                    SettingsSidebarOverWindowRow(
                        title: layoutTitle, symbol: "rectangle.3.group.fill", command: .customizeLayout,
                        help: "Customize the window’s layout",
                        identifier: "settings-layout"
                    ) {
                        layoutCommands.actions.perform(.customizeLayout)
                    }
                }
            }
        }
    }

    private var spacesTitle: String { String(localized: SettingsDestination.spaces.title) }
    private var layoutTitle: String { String(localized: "Layout") }

    private var showsSpaces: Bool {
        matches(spacesTitle) || SettingsDestination.spaces.matchesSearchQuery(navigation.query, locale: locale)
    }

    /// The commands that open the layout editor, where the window has one.
    private var layoutCommands: BrowserWindowCommands? {
        windowCommands.flatMap { $0.actions.canPerform(.customizeLayout) ? $0 : nil }
    }

    private var showsLayout: Bool {
        layoutCommands != nil
            && (matches(layoutTitle) || matches(String(localized: BrowserCommand.customizeLayout.title))
                || BrowserCommand.customizeLayout.searchTerms.map { matches(String(localized: $0)) } == true)
    }

    /// Whether `title` shows under the search: always while it is empty.
    private func matches(_ title: String) -> Bool {
        navigation.query.isEmpty || title.localizedStandardContains(navigation.query)
    }

    /// The first row the search leaves in the list, nil where it finds none.
    private var firstResult: String? {
        let groups = visibleGroups
        if let first = groups.first?.first { return first.id }
        if showsSpaces { return SettingsSidebarOverWindowRow.id(of: .showSpaces) }
        if showsLayout { return SettingsSidebarOverWindowRow.id(of: .customizeLayout) }
        return groups.dropFirst().joined().first?.id
    }

    // MARK: - Selection

    /// The list's selection. A page without a row selects the row it lives
    /// under; clearing the selection is ignored, so a pane is always shown.
    private var selection: Binding<BrowserSettingsSidebarItem?> {
        Binding {
            navigation.selection.row
        } set: { item in
            item?.select(on: tabState) { id in
                openSpace(id, tab: navigation.matchingSpaceTab(locale: locale, in: state))
            }
        }
    }

    /// Shows the first results of a search, or the picked row without one.
    private func followSearch(_ reader: ScrollViewProxy) {
        guard !navigation.query.isEmpty else { return revealSelection(reader) }
        // The first row can't stand at the list's foot, so the list stops at
        // its very top, the room over that row included.
        if let firstResult { reader.scrollTo(firstResult, anchor: .bottom) }
    }

    /// Scrolls the list as far as it takes to show the picked row, if the
    /// list has it.
    private func revealSelection(_ reader: ScrollViewProxy) {
        guard case .destination(let destination) = navigation.selection.row else { return }
        reader.scrollTo(destination.id)
    }
}

/// A row that opens something over the window rather than a pane: its
/// symbol in the tint, its title, and a mark at its end that says it leaves
/// Settings.
private struct SettingsSidebarOverWindowRow: View {
    // MARK: - Variables

    let title: String
    let symbol: String
    let command: BrowserCommand
    let help: LocalizedStringResource
    let identifier: String
    let action: () -> Void

    // MARK: - Actions - Finding

    /// What the list scrolls to the row that runs `command` by.
    static func id(of command: BrowserCommand) -> String { command.name }

    // MARK: - Actions - Presentation

    var body: some View {
        Button(action: action) {
            HStack(spacing: BrowserSettingsSidebarMetrics.overWindowRowSpacing) {
                Label {
                    Text(title)
                } icon: {
                    Image(systemName: symbol)
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .modifier(SettingsSidebarOverWindowHoverModifier())
        .commandHelp(command, titled: String(localized: help))
        .accessibilityIdentifier(identifier)
        .id(Self.id(of: command))
    }
}

private struct SettingsSidebarOverWindowHoverModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .onHover { isHovered = $0 }
            .listRowBackground(
                Color.clear
                    .crestInteractiveSurface(isSelected: false, isHovering: isHovered)
                    .padding(.horizontal, BrowserSettingsSidebarMetrics.rowHighlightInset)
            )
    }
}

private struct SettingsSidebarRowModifier: ViewModifier {
    let item: BrowserSettingsSidebarItem
    let isSelected: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .listRowBackground(
                Color.clear
                    .crestInteractiveSurface(isSelected: false, isHovering: isHovered && !isSelected)
                    .padding(.horizontal, BrowserSettingsSidebarMetrics.rowHighlightInset)
            )
            .tag(item)
    }
}

extension View {
    /// A sidebar row for `item`, wearing Crest's hover surface while the
    /// pointer is over it unless it is the selected row.
    fileprivate func settingsSidebarRow(
        _ item: BrowserSettingsSidebarItem,
        isSelected: Bool
    ) -> some View {
        modifier(SettingsSidebarRowModifier(item: item, isSelected: isSelected))
    }
}

private enum BrowserSettingsSidebarMetrics {
    /// Matches the inset of the sidebar's own selection highlight.
    static let rowHighlightInset: CGFloat = 10
    /// The room between a row that opens something over the window and the
    /// mark at its end.
    static let overWindowRowSpacing: CGFloat = 6
}
