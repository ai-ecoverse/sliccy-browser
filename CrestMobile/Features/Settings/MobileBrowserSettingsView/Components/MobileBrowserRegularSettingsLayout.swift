import SwiftUI

/// Settings in a regular window: the list beside the open page where both fit,
/// and one of them at a time where they don't.
///
/// The page keeps its place either way, so turning the device or docking the
/// sidebar brings the list or takes it away and leaves the page, what is typed
/// in it and what it presents as they were.
///
/// No stack holds the page. On iPhone Duo the whole window sits in one that
/// carries its side toolbar, and a stack within a stack hands its pages to the
/// outer one, which would lay a page over the browser.
struct MobileBrowserRegularSettingsLayout: View {
    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileBrowserPageStore
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    @Bindable var state: MobileBrowserSettingsState
    /// Whether the list stands beside the page rather than in its place.
    let showsListBesidePage: Bool
    let dismiss: (() -> Void)?

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    /// The columns the system last chose for itself, as it does when the
    /// device turns, until the room Settings has takes the choice back.
    @State private var systemColumns: NavigationSplitViewVisibility?

    /// The page on show, which beside the list is never none.
    private var shownPage: BrowserSettingsDestination? {
        state.path.last ?? (showsListBesidePage ? state.selection : nil)
    }

    // MARK: - Actions - Drawing

    var body: some View {
        // Only the room Settings has shows or hides the list, so nothing here
        // offers to.
        NavigationSplitView(columnVisibility: columns) {
            MobileBrowserSettingsDestinationList(
                selection: listSelection,
                searchText: $state.searchText,
                state: browser.core.state
            )
            .navigationTitle("Settings")
            .toolbar(removing: .sidebarToggle)
        } detail: {
            ZStack {
                if let shownPage {
                    page(shownPage)
                        .transition(.move(edge: .trailing))
                        .zIndex(1)
                } else {
                    list
                }
            }
            .modifier(MobileSettingsRailMargin())
            .toolbar(removing: .sidebarToggle)
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: systemColumns) { systemColumns = nil }
    }

    private func page(_ destination: BrowserSettingsDestination) -> some View {
        MobileBrowserSettingsDestinationPage(
            destination: destination,
            browser: browser,
            pages: pages,
            spaceAccess: spaceAccess,
            dataDeleter: dataDeleter
        )
        // The page beside the list that nobody opened counts as open once it is
        // touched, so what is typed in it stays when the list goes. Left
        // alone, it gives way to the list.
        .modifier(
            BrowserPlatformObservedTapModifier {
                if showsListBesidePage, state.path.isEmpty { state.show(destination) }
            }
        )
        // The window's controls across its top cover all of this page's own bar.
        .safeAreaInset(edge: .top, spacing: 0) {
            if !showsListBesidePage, controlPlacement.carriesControlsInTopBar {
                titleBack(from: destination)
                    .padding(.horizontal, CrestSpacing.extraLarge)
                    .background(.bar)
            }
        }
        .navigationTitle(Text(destination.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !showsListBesidePage {
                // Down a side toolbar the item would lie under the window's own
                // controls, so there the page's title leads back.
                if controlPlacement.runsDownSide {
                    ToolbarItem(placement: .principal) { titleBack(from: destination) }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back", systemImage: "chevron.backward", action: showList)
                    }
                }
            }
            MobileBrowserSettingsToolbar(dismiss: dismiss)
        }
    }

    /// The page's title, which leads back to the list.
    private func titleBack(from destination: BrowserSettingsDestination) -> some View {
        Button(action: showList) {
            Label(destination.title, systemImage: "chevron.backward")
                .labelStyle(.titleAndIcon)
                .font(.headline)
                .frame(minHeight: CrestLayout.minimumHitTarget)
                .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(Text("Back"))
    }

    private func showList() {
        CrestMotion.perform(.navigation) { state.showList() }
    }

    private var list: some View {
        MobileBrowserSettingsPageList(
            searchText: $state.searchText,
            state: browser.core.state,
            lastOpened: state.lastOpened
        ) { destination in
            Button {
                CrestMotion.perform(.navigation) { state.show(destination) }
            } label: {
                HStack {
                    MobileSettingsDestinationRow(destination: destination)
                    Spacer(minLength: CrestSpacing.small)
                    CrestFormDisclosureChevron()
                }
                .contentShape(.rect)
            }
            .foregroundStyle(.primary)
        }
        .toolbar { MobileBrowserSettingsToolbar(dismiss: dismiss) }
    }

    private var columns: Binding<NavigationSplitViewVisibility> {
        Binding {
            systemColumns ?? (showsListBesidePage ? .all : .detailOnly)
        } set: {
            systemColumns = $0
        }
    }

    /// A pick in the list beside the page replaces the page in place.
    private var listSelection: Binding<BrowserSettingsDestination> {
        Binding {
            state.selection
        } set: {
            state.show($0)
        }
    }
}

/// Keeps a form's cards off the page's edge beside a rail of controls. The form
/// runs under the rail, and the system ends its cards where the rail's safe
/// area starts, with no margin of their own.
private struct MobileSettingsRailMargin: ViewModifier {
    // MARK: - Variables

    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement
    @State private var railEdges: Edge.Set = []

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(controlPlacement.runsDownSide ? railEdges : [], CrestSpacing.extraLarge)
            .onGeometryChange(for: Edge.Set.self) { proxy in
                var edges: Edge.Set = []
                if proxy.safeAreaInsets.leading > 0 { edges.insert(.leading) }
                if proxy.safeAreaInsets.trailing > 0 { edges.insert(.trailing) }
                return edges
            } action: {
                railEdges = $0
            }
    }
}
