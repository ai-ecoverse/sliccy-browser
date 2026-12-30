import SwiftUI

struct MobileSpaceSettingsView: View {
    @Environment(\.browserSettingsUsesLiveSidebar) private var usesLiveSidebar
    @Environment(\.browserSettingsSelectLiveSpace) private var liveSpaceSelection
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.mobileWindowAnchor) private var windowAnchor
    let browser: BrowserStore
    let spaceAccess: BrowserSpaceAccessController
    let dataDeleter: any BrowserSpaceDataDeleting

    @State private var selectedSpaceID: UUID?
    @State private var editorSection = BrowserSpaceEditorSection.appearance
    @State private var editingAppearanceSpace: SpaceModel?
    @State private var forgeStep = CrestStudioStep.shape
    /// Whether the look's page puts the Space's name into editing as it shows.
    @State private var requestsRename = false
    @State private var pendingGroupChange: BrowserSpaceGroupChange?
    @State private var pendingDeletion: BrowserSpaceDeletionRequest?
    @State private var downloads = BrowserSpaceDownloadSettingsModel()

    var body: some View {
        Group {
            if usesLiveSidebar {
                liveWorkspace
            } else {
                compactSettings
            }
        }
        .crestRepairsSpaceSelection($selectedSpaceID, in: browser)
        .browserSpaceGroupChangeConfirmation($pendingGroupChange, browser: browser, spaceAccess: spaceAccess)
        .browserSpaceDeletionConfirmation(
            $pendingDeletion, browser: browser, spaceAccess: spaceAccess, dataDeleter: dataDeleter
        )
        .task(id: editedSpaceID) {
            if let editedSpaceID { downloads.refresh(for: editedSpaceID) }
        }
        .fullScreenCover(item: $editingAppearanceSpace) { requested in
            NavigationStack {
                appearanceWorkspace(for: requested)
                    .navigationTitle("Space appearance")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { editingAppearanceSpace = nil }
                        }
                    }
            }
        }
    }

    private var compactSettings: some View {
        BrowserSettingsPane(.spaces) {
            MobileSpaceSelectionSection(
                browser: browser,
                selectedSpaceID: Binding(get: { editedSpaceID }, set: { selectEditedSpace($0) }),
                follower: menuFollower
            )

            if let space, !browser.isPrivateBrowsing {
                Section {
                    groupCrestRow(for: space)
                }
            }

            if let space, canReveal(space) {
                MobileSpaceCustomizationSection(
                    space: space,
                    editAppearance: { editingAppearanceSpace = space }
                )

                detailSections(for: space)
            } else if let space {
                BrowserSettingsPrivateSpaceAccessSection(
                    space: space,
                    accessController: spaceAccess,
                    detail: "Unlock this Space to see its settings."
                )
            }
        }
    }

    private var liveWorkspace: some View {
        VStack(spacing: 0) {
            MobileSpaceSettingsWorkspaceToolbar(
                browser: browser,
                selectedSpaceID: Binding(get: { editedSpaceID }, set: { selectEditedSpace($0) }),
                section: $editorSection,
                follower: menuFollower)
            if let space, !browser.isPrivateBrowsing {
                groupCrestRow(for: space)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CrestSpacing.extraLarge)
                    .padding(.bottom, CrestSpacing.medium)
                    .background(CrestBrandTheme.flyout)
            }
            Divider()
            if let space {
                if canReveal(space) {
                    Group {
                        switch editorSection.kind {
                        case .appearance:
                            BrowserCrestForge(
                                branding: browser.spaceBrandingBinding(in: space),
                                symbol: browser.spaceSymbolBinding(in: space), step: $forgeStep,
                                name: browser.spaceNameBinding(in: space), requestsRename: $requestsRename)
                        case .settings:
                            Form {
                                detailSections(for: space)
                            }
                        }
                    }
                    .id(space.id)
                } else {
                    BrowserSettingsPane(.spaces) {
                        BrowserSettingsPrivateSpaceAccessSection(
                            space: space, accessController: spaceAccess,
                            detail: "Unlock this Space to see its settings.")
                    }
                }
            } else {
                ContentUnavailableView("Select a Space", systemImage: "square.grid.2x2")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CrestBrandTheme.canvas)
    }

    /// The crests of `space`'s group, which pick the Space these settings
    /// edit, start a Sub-Space and, from each crest's menu, change the group.
    private func groupCrestRow(for space: SpaceModel) -> some View {
        BrowserSpaceGroupCrestRow(
            follower: menuFollower, space: space, style: .touch, metrics: .touch, draggedSpaceID: .constant(nil),
            select: { selectEditedSpace($0) }, addSubSpace: addSubSpace)
    }

    /// What the menus of the Spaces and of the group's crests leave to these
    /// settings.
    private var menuFollower: BrowserSpaceMenuFollower {
        BrowserSpaceMenuFollower(
            browser: browser, spaceAccess: spaceAccess, rename: rename, editAppearance: editAppearance(of:),
            showAddedSubSpace: { selectEditedSpace($0) }, requestGroupChange: { pendingGroupChange = $0 },
            requestDeletion: { pendingDeletion = $0 })
    }

    /// Edits the name of the Space `id`, which its look's page shows.
    private func rename(_ id: UUID) {
        editAppearance(of: id)
        requestsRename = true
    }

    /// Edits the look of the Space `id`, over which its name is typed too.
    private func editAppearance(of id: UUID) {
        selectEditedSpace(id)
        if usesLiveSidebar {
            editorSection = .appearance
        } else {
            editingAppearanceSpace = browser.spaceModel(id)
        }
    }

    /// Starts a Sub-Space after `spaceID`, in its group, and edits it.
    private func addSubSpace(after spaceID: UUID) {
        do throws(Rejection) {
            try browser.addSubSpace(after: spaceID)
        } catch {
            BrowserNoticeCenter.shared.post(.failure(error.explanation))
            return
        }
        BrowserSpaceGroupUpdateNotice.showIfDue()
        selectEditedSpace(browser.selectedSpaceID)
    }

    private func detailSections(for space: SpaceModel) -> some View {
        BrowserSpaceSettingsSections(
            browser: browser,
            space: space,
            spaceAccess: spaceAccess,
            dataDeleter: dataDeleter,
            downloads: downloads.settings(for: space, over: MobileBrowserDialogPresenter(in: windowAnchor)),
            dismissKeyboard: { windowAnchor?.putKeyboardAway() })
    }

    private func selectEditedSpace(_ id: UUID?) {
        selectedSpaceID = id
        if usesLiveSidebar, let id, id != browser.shownSpace?.id { liveSpaceSelection?.select(id) }
    }

    @ViewBuilder
    private func appearanceWorkspace(for requested: SpaceModel) -> some View {
        if let currentSpace = browser.spaceModel(requested.id),
            canReveal(currentSpace)
        {
            BrowserCrestForge(
                branding: browser.spaceBrandingBinding(in: currentSpace),
                symbol: browser.spaceSymbolBinding(in: currentSpace), step: $forgeStep,
                name: browser.spaceNameBinding(in: currentSpace), requestsRename: $requestsRename,
                listsSteps: horizontalSizeClass == .compact)
        }
    }

    private var editedSpaceID: UUID? {
        usesLiveSidebar ? browser.selectedSpaceID : selectedSpaceID
    }

    private var space: SpaceModel? {
        guard let editedSpaceID else { return nil }
        return browser.spaceModel(editedSpaceID)
    }

    private func canReveal(_ space: SpaceModel) -> Bool {
        !spaceAccess.isLocked(space)
    }
}
