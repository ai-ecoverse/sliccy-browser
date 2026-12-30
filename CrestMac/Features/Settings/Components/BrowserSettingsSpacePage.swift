import SwiftUI

/// One Space's settings: its crest and name over a tab bar of its pages. In
/// the Space manager it closes with a button beside its actions.
struct BrowserSettingsSpacePage: View {
    let browser: BrowserStore
    let pages: BrowserPagePool
    let space: SpaceModel
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting
    @Bindable var tabState: BrowserSettingsTabState
    let openSpace: BrowserSettingsOpenSpaceAction
    let addSubSpace: (UUID) -> Void
    /// Closes the page where it stands beside its Space's card, or nil in
    /// Settings, where it stays.
    var close: (() -> Void)?

    @State private var downloads = BrowserSpaceDownloadSettingsModel()
    @State private var pendingDeletion: BrowserSpaceDeletionRequest?
    @State private var pendingGroupChange: BrowserSpaceGroupChange?
    @State private var showsArtworkCredits = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if !browser.isPrivateBrowsing {
                BrowserSpaceGroupCrestRow(
                    follower: menuFollower, space: space, draggedSpaceID: $tabState.draggedSpaceID,
                    select: { openSpace($0) }, addSubSpace: addSubSpace
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }
            Divider()

            if spaceAccess.isLocked(space) {
                BrowserSettingsPane(.spaces) {
                    BrowserSettingsPrivateSpaceAccessSection(
                        space: space,
                        accessController: spaceAccess,
                        detail: "Unlock this Space to see its settings."
                    )
                }
            } else {
                tabPicker
                tabContent
                    .environment(\.browserSettingsScrollKey, "space-\(space.id)-\(tab.name)")
                    .id(tab)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(CrestBrandTheme.canvas)
        .browserSpaceDeletionConfirmation(
            $pendingDeletion, browser: browser, spaceAccess: spaceAccess, dataDeleter: dataDeleter
        )
        .browserSpaceGroupChangeConfirmation($pendingGroupChange, browser: browser, spaceAccess: spaceAccess)
        .sheet(isPresented: $showsArtworkCredits) {
            BrowserCrestArtworkCredits()
        }
    }

    /// What the menus of the Space and of its group's crests leave to the page.
    private var menuFollower: BrowserSpaceMenuFollower {
        BrowserSpaceMenuFollower(
            browser: browser, spaceAccess: spaceAccess, openSpace: openSpace,
            requestGroupChange: { pendingGroupChange = $0 }, requestDeletion: { pendingDeletion = $0 },
            showArtworkCredits: { showsArtworkCredits = true })
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            BrowserSpaceIdentityIcon(space: space, size: 26)
            BrowserInlineSpaceName(
                name: browser.spaceNameBinding(in: space),
                size: 18,
                titleFont: .title3.weight(.semibold),
                requestsEditing: renameRequest
            )
            .disabled(spaceAccess.isLocked(space))
            Menu {
                BrowserSpaceSettingsMenuRows(space: space, follower: menuFollower) {
                    SpacePageMenu(workspaceID: $0, windowID: $1, spaceID: $2)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Space actions")
            .accessibilityLabel("Space actions")
            .accessibilityIdentifier("space-settings-menu")
            if let close {
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .buttonStyle(CrestChromeButtonStyle())
                    .help("Close")
                    .accessibilityIdentifier("space-settings-close")
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 52)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings-page-header")
    }

    private var renameRequest: Binding<Bool> {
        Binding {
            tabState.renameSpaceID == space.id
        } set: { requested in
            if !requested, tabState.renameSpaceID == space.id { tabState.renameSpaceID = nil }
        }
    }

    // MARK: - Tabs

    private var tabs: [BrowserSpaceSettingsTab] {
        BrowserSpaceSettingsTab.provided(in: browser.core.state)
    }

    /// The tab shown: the one last chosen, while this device offers it.
    private var tab: BrowserSpaceSettingsTab {
        tabs.contains(tabState.spaceTab) ? tabState.spaceTab : .appearance
    }

    private var tabPicker: some View {
        Picker("Page", selection: Binding(get: { tab }, set: { tabState.spaceTab = $0 })) {
            ForEach(tabs) { tab in
                Text(tab.title).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("space-settings-tabs")
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .appearance:
            BrowserSpaceEditorView(browser: browser, space: space)
        case .browsing:
            browsingPane
        case .privacy:
            BrowserPrivacySettingsPane(
                browser: browser,
                spaceAccess: spaceAccess,
                permissionCenter: pages.permissionCenter,
                fixedSpaceID: space.id
            )
        case .extensions:
            BrowserEngineExtensionSettingsPane(browser: browser, spaceAccess: spaceAccess, spaceID: space.id)
        default:
            EmptyView()
        }
    }

    /// The Space's browsing, downloads and deletion, with its download
    /// settings read fresh whenever the Space changes.
    private var browsingPane: some View {
        BrowserSettingsPane(.spaces) {
            BrowserSettingsCorePage(
                destination: .spaces, core: browser.core,
                question: SettingsSpaceTabContent(
                    tab: .browsing, workspaceID: browser.profileSettingsBrowser.family.workspaceID,
                    spaceID: space.id, systemFeatures: []
                ),
                surfaces: BrowserSettingsSurfaceViews(
                    browser: browser, space: space,
                    downloadSettings: downloads.settings(for: space)
                ),
                openDestination: { tabState.navigation.selection = .destination($0) },
                wrapsForm: false
            )
            .id(space.id)
            BrowserSpaceDeletionSection(browser: browser, spaceID: space.id, dataDeleter: dataDeleter)
        }
        .task(id: space.id) { downloads.refresh(for: space.id) }
    }
}

/// Who drew the crest artwork.
private struct BrowserCrestArtworkCredits: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Artwork Credits").font(.headline)
            ScrollView {
                Text(HeraldicArtworkCredits.text)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420, height: 360)
    }
}
