import SwiftUI

/// One chip of the tab strip: a tab, a folder or a split.
struct BrowserLayoutTabChip: View {
    // MARK: - Static Variables

    /// A folder's heading across a bar: the size and tracking of its name in
    /// small capitals, the room after it before the tabs on its band, and
    /// how far in from that end the line before them stands.
    private static let headingSize: CGFloat = 10.5
    private static let headingTracking: CGFloat = 0.7
    private static let headingCountSize: CGFloat = 11
    private static let headingBandEnd: CGFloat = 10
    private static let headingLineInset: CGFloat = 4
    /// How large a folder's artwork draws, beside a tab's 16-point favicon.
    private static let artworkSize: CGFloat = 14
    private static let artworkWidth: CGFloat = 20

    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let row: SidebarRow
    let isRail: Bool
    /// Whether the chip takes the window's selection, which glides to and
    /// from it, rather than drawing its own.
    var glidesSelection = false
    /// Whether the chip shows its title; a chip without is its favicon,
    /// centred.
    var showsTitle = true
    /// What the strip across a bar draws for the row, whose folder opens on
    /// its band there; nil elsewhere, where a folder's chip shows its tabs in
    /// a popover.
    var item: BrowserLayoutStripItem?
    /// Tells the strip a tab of it is closing, so the chips keep their
    /// widths while the pointer stays on it.
    var willClose: () -> Void = {}
    /// Hears a tab chosen, as the popover that lists the chip goes then.
    var didChoose: () -> Void = {}

    @Environment(\.browserLayoutSelection) private var selection
    @State private var isHovering = false
    /// Whether the pointer is on the Close button, whose tooltip then shows
    /// alone.
    @State private var isHoveringClose = false
    @State private var showsFolder = false
    /// Whether a folder's chip asks before deleting the folder, which takes
    /// what it holds along.
    @State private var isConfirmingDeletion = false
    /// What the chip's menu is changing of the tab or folder, in a popover.
    @State private var editedField: BrowserLayoutChipEdits.Field?
    /// The saved address the chip's menu asked to edit, or nil.
    @State private var addressEdit: BrowserSavedAddressEditPopover.Request?
    /// Where the chip stands, which a folder's popover opens from toward the
    /// window's free room.
    @State private var opening = BrowserLayoutAnchor()

    // MARK: - Actions - Presentation

    var body: some View {
        Button(action: activate) {
            label
                .frame(maxWidth: .infinity, alignment: isTitled ? .leading : .center)
                .padding(.leading, isTitled ? 8 : 0)
                .padding(.trailing, isTitled ? (leadsBand ? Self.headingBandEnd : 8) : 0)
                // As tall as a button's plate, so a chip lines up with the
                // buttons in its row.
                .frame(height: BrowserLayoutGrid.plateHeight)
                .frame(width: isRail ? 32 : nil)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The chip's own name, apart from its Close button's.
        .accessibilityLabel(Text(verbatim: title))
        .overlay(alignment: isTitled ? .trailing : .center) {
            if showsClose {
                BrowserLayoutChipClose(
                    size: 18, closesShownTab: model.browser.selectedTabID(in: space.id) == row.id,
                    isHovering: $isHoveringClose
                ) { close(row.id) }
                .padding(.trailing, isTitled ? 4 : 0)
            }
        }
        .accessibilityValue(folderValue)
        .modifier(
            BrowserLayoutChipSurface(
                space: space, selectionTabIDs: glidesSelection ? selectionTabIDs : [], isSelected: isSelected,
                isHovering: isHovering)
        )
        .overlay(alignment: .trailing) {
            // A line of the folder's colour stands between a folder's
            // heading and the tabs on its band.
            if leadsBand {
                Rectangle()
                    .fill(folderColor.opacity(CrestOpacity.folderBorder))
                    .frame(width: 1, height: 16)
                    .padding(.trailing, Self.headingLineInset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .help(Text(verbatim: isHoveringClose ? "" : title))
        .background { BrowserLayoutAnchorHost(anchor: opening) }
        .crestPopover(isPresented: $showsFolder, arrowEdge: opening.openingEdge) {
            BrowserLayoutFolderList(model: model, space: space, folderID: row.id) { showsFolder = false }
        }
        .modifier(BrowserLayoutChipEditor(edits: edits, field: shownField, anchor: opening))
        .modifier(
            BrowserSavedAddressEditPopover(tabID: row.id, request: $addressEdit, macArrowEdge: opening.openingEdge) {
                model.browser.setSavedAddress($0, for: row.id, matching: assignment)
            }
        )
        .onHover { isHovering = $0 }
        .modifier(BrowserPlatformRowAuxiliaryClickModifier(perform: middleClick))
        .contextMenu { menu }
        .background {
            if let folder {
                Color.clear
                    .modifier(
                        BrowserFolderDeletionDialog(
                            folder: folder, space: space, isPresented: $isConfirmingDeletion,
                            delete: {
                                _ = model.browser.deleteFolderAndContents(folder.id, matching: assignment)
                            }))
            }
        }
    }

    /// The menu the chip's row offers in the sidebar, a tab's or a
    /// folder's.
    @ViewBuilder private var menu: some View {
        if let context {
            if let folder {
                BrowserSidebarMenu(
                    subject: .folder(folder.id), context: context, assignment: assignment,
                    editing: BrowserSidebarMenuEditing(
                        rename: { model.sidebarInteraction.beginRenaming(folder: folder.id, in: space) },
                        changeIcon: { editedField = .icon }, changeColor: { editedField = .color },
                        nameNestedFolder: { nameNestedFolder($0, in: folder) }),
                    confirmDeletion: { isConfirmingDeletion = true })
            } else if row.kind == .tab {
                BrowserSidebarMenu(
                    subject: .tab(row.id), context: context, assignment: assignment,
                    editing: BrowserSidebarMenuEditing(
                        rename: { editedField = .name }, changeIcon: { editedField = .icon },
                        editAddress: { [tabID = row.id] in addressEdit = .init(tabID: tabID, address: $0) }))
            }
        }
    }

    /// Whether a folder stands open, as VoiceOver says it; nothing for a tab.
    private var folderValue: Text {
        guard let folder else { return Text(verbatim: "") }
        return Text(BrowserChromeAccessibility.folderValue(isExpanded: item?.isOpen ?? !folder.isCollapsed))
    }

    @ViewBuilder private var label: some View {
        if isFolderHeading {
            folderHeading
        } else {
            rowLabel
        }
    }

    /// A tab's favicon and title, or a folder's artwork and name with the
    /// chevron of the list it opens.
    private var rowLabel: some View {
        HStack(spacing: 6) {
            icons
                // A narrow shown tab's favicon gives way to Close under the
                // pointer.
                .opacity(showsClose && !isTitled ? 0 : 1)
            if isTitled {
                Text(verbatim: title)
                    .font(.system(size: 12, weight: look.readsSelected || folder != nil ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .browserTabResidency(isLoaded: isLoaded)
                    .padding(.trailing, showsClose ? 16 : 0)
                if row.kind == .folder {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A folder's heading across a bar, on its band, in its colour as it reads
    /// there where the person tints the titles of its kind: its artwork, a
    /// group's as well as a folder's, and its name in small capitals.
    /// It ends in how many tabs it holds, where the person has its kind say so,
    /// unless it stands open. A chip with no room for the name shows the
    /// artwork alone.
    private var folderHeading: some View {
        HStack(spacing: 6) {
            folderArtwork
            if isTitled {
                Text(verbatim: title)
                    .font(.system(size: Self.headingSize, weight: .heavy))
                    .tracking(Self.headingTracking)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let folder, item?.isOpen == false, Self.showsCount(of: folder) {
                    Text(space.tabIDs(inFolder: row.id).count, format: .number)
                        .font(.system(size: Self.headingCountSize, weight: .bold))
                        .monospacedDigit()
                }
            }
        }
        .modifier(
            BrowserLayoutFolderHeadingInk(
                color: folder?.displayColor ?? .folderDefault, tintsTitle: folder.map(Self.tintsTitle(of:)) ?? false))
    }

    /// The folder as the sidebar draws it: the emoji or symbol the person
    /// chose for it, in its colour, open while all it holds shows after it.
    private var folderArtwork: some View {
        BrowserFolderArtwork(
            symbol: folder?.displaySymbol ?? "folder", color: folder?.displayColor ?? .folderDefault,
            isExpanded: item?.isOpen ?? false
        )
        .font(.system(size: Self.artworkSize))
        .frame(width: Self.artworkWidth, height: 16)
        .accessibilityHidden(true)
    }

    /// Whether the chip shows its title: across a bar with the room for it.
    private var isTitled: Bool { !isRail && showsTitle }

    /// Whether the chip is a folder's heading across a bar, which opens the
    /// folder in the row, and whether tabs follow it on its band.
    private var isFolderHeading: Bool { row.kind == .folder && item != nil }
    private var leadsBand: Bool { isFolderHeading && item?.leadsBand == true }

    /// Whether the chip offers Close: a tab's under the pointer, and the
    /// shown tab's while it has its title.
    private var showsClose: Bool {
        guard !isRail, row.kind == .tab else { return false }
        return isTitled ? isHovering || (isSelected && item != nil) : isHovering && isSelected
    }

    @ViewBuilder private var icons: some View {
        if row.kind == .folder {
            folderArtwork
        } else {
            HStack(spacing: 2) {
                ForEach(row.members.prefix(isRail ? 1 : 3), id: \.self) { tabID in
                    if let tab = space.shownTab(tabID) {
                        TabStateFaviconView(
                            tab: tab, favicons: model.browser.core.state.favicons, profileID: space.profileID,
                            size: 16
                        )
                        .browserTabResidency(isLoaded: context?.isLoaded(tabID) ?? true)
                    }
                }
            }
        }
    }

    // MARK: - Actions - Reading

    private var folder: FolderStateModel? {
        row.kind == .folder ? space.folders.model(row.id) : nil
    }

    /// What the chip's row knows and acts through in the sidebar.
    private var context: BrowserSidebarListContext? {
        model.browser.windowModel.map {
            .layout(of: space, window: $0, in: model, interaction: model.sidebarInteraction)
        }
    }

    private var assignment: BrowserSpaceRuntimeAssignment { BrowserSpaceRuntimeAssignment(space: space) }

    private func folderAssignment(_ folder: FolderStateModel) -> BrowserFolderRuntimeAssignment {
        BrowserFolderRuntimeAssignment(folderID: folder.id, spaceID: space.id, profileID: space.profileID)
    }

    /// Whether the chip's tab holds a page in this window; a folder's chip
    /// always reads as one that does.
    private var isLoaded: Bool {
        row.kind == .folder || row.members.contains { context?.isLoaded($0) ?? true }
    }

    private var folderColor: Color {
        (folder?.displayColor ?? .folderDefault).color
    }

    private var title: String {
        if let folder { return folder.shownTitle }
        let state = isLoaded ? model.browser.core.state : nil
        return row.members.compactMap { space.shownTab($0)?.shownTitle(in: state) }.joined(separator: " · ")
    }

    /// Whether the chip shows the window's tab: one of its own, or one in
    /// the folder it lists in a popover.
    private var isSelected: Bool {
        !isFolderHeading && Self.shows(row, in: space, of: model)
    }

    /// The tabs the chip wears the window's selection for: its own, or those
    /// of the folder it lists in a popover. Across a bar a folder's tabs wear
    /// it on their own chips, on its band.
    private var selectionTabIDs: [UUID] {
        guard row.kind == .folder else { return row.members }
        return isFolderHeading ? [] : space.tabIDs(inFolder: row.id)
    }

    /// What the chip draws of the selection: what the window's selection on
    /// its way says, or all of it where the chip shows the window's tab.
    private var look: BrowserSidebarRowLook {
        BrowserLayoutChipSurface.look(
            of: glidesSelection ? selectionTabIDs : [], isSelected: isSelected, in: selection)
    }

    /// Whether `folder`'s heading says how many tabs it holds, as the
    /// person has the sidebar's folders, or groups, do.
    private static func showsCount(of folder: FolderStateModel) -> Bool {
        BrowserDeviceAppearanceStore.shared[keyPath: folder.kind.showsTabCounts]
    }

    /// Whether `folder`'s name wears its colour, as the person has the
    /// sidebar's folders, or groups, do.
    private static func tintsTitle(of folder: FolderStateModel) -> Bool {
        BrowserDeviceAppearanceStore.shared[keyPath: folder.kind.tintsTitle]
    }

    /// How wide the heading of `folder` draws across a bar with its name: its
    /// artwork and name, then the count of its tabs, where it says so, unless
    /// it stands open, and the room at its end, before the tabs on the band it
    /// may lead.
    static func headingWidth(
        of folder: FolderStateModel, in space: SpaceModel, isOpen: Bool, leadsBand: Bool
    ) -> CGFloat {
        let name = (folder.shownTitle.uppercased() as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: headingSize, weight: .heavy), .kern: headingTracking,
        ])
        let start = 8 + artworkWidth + 6 + name.width.rounded(.up)
        let end = leadsBand ? headingBandEnd : 8
        guard !isOpen, showsCount(of: folder) else { return start + end }
        let count = (String(space.tabIDs(inFolder: folder.id).count) as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: headingCountSize, weight: .bold)
        ])
        return start + 6 + count.width.rounded(.up) + end
    }

    /// Whether the window shows a tab of `row`: one of its own, or one
    /// inside the folder it is.
    static func shows(_ row: SidebarRow, in space: SpaceModel, of model: BrowserRootModel) -> Bool {
        guard let shown = model.browser.windowModel?.shownTabIDs else { return false }
        if row.kind == .folder {
            return space.tabIDs(inFolder: row.id).contains { shown.contains($0) }
        }
        return row.members.contains { shown.contains($0) }
    }

    // MARK: - Actions - Editing

    /// What the chip's menu changes of its tab or folder.
    private var edits: BrowserLayoutChipEdits? {
        if let folder { return .folder(folder, in: space, of: model.browser) }
        guard row.kind == .tab else { return nil }
        return space.shownTab(row.id).map { .tab($0, in: space, of: model.browser) }
    }

    /// What the chip changes now: what its menu asked for, or a folder's name
    /// while the window asks for it, as it does for one just made.
    private var shownField: Binding<BrowserLayoutChipEdits.Field?> {
        Binding {
            isNamingFolder ? .name : editedField
        } set: { field in
            if field == nil, isNamingFolder { model.sidebarInteraction.editingFolderRequest = nil }
            editedField = field
        }
    }

    private var isNamingFolder: Bool {
        folder.map { model.sidebarInteraction.editingFolderRequest == folderAssignment($0) } ?? false
    }

    /// Shows the folder `nestedID`, just made inside `folder`, there and asks
    /// for its name. Inside a closed folder the folders around it open first,
    /// as in the sidebar.
    private func nameNestedFolder(_ nestedID: UUID, in folder: FolderStateModel) {
        if let item {
            if item.isInClosedFolder { model.browser.expandFolders(around: folder.id, matching: assignment) }
            model.browser.setFolderCollapsed(folder.id, matching: assignment, isCollapsed: false)
        } else {
            showsFolder = true
        }
        model.sidebarInteraction.beginRenaming(folder: nestedID, in: space)
    }

    // MARK: - Actions - Choosing

    private func activate() {
        // A press that lifted the chip, or let go of a lift, chooses nothing.
        guard !model.sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        if let folder, let item {
            CrestMotion.perform(.selectionGlide) {
                // Inside a closed folder it opens there, as in the sidebar.
                if item.isInClosedFolder {
                    model.sidebarInteraction.collapsedFolderVisibility(for: folderAssignment(folder)).state
                        .openInClosedFolder(!item.isOpen)
                }
                _ = model.browser.setFolderCollapsed(folder.id, matching: assignment, isCollapsed: item.isOpen)
            }
            return
        }
        if row.kind == .folder {
            showsFolder.toggle()
            return
        }
        guard let tabID = row.members.first else { return }
        model.browser.selectTab(tabID)
        model.pages.select()
        didChoose()
    }

    private func close(_ tabID: UUID) {
        willClose()
        Self.close(tabID, in: space, of: model)
    }

    /// What a middle click on the chip does: a tab's chip puts it away, and a
    /// folder's does nothing.
    private var middleClick: (@MainActor () -> Void)? {
        row.kind == .tab ? dismissFromMiddleClick : nil
    }

    /// Puts the chip's tab away as a middle click on its row in the sidebar
    /// does: an open tab closes, and a saved one unloads.
    private func dismissFromMiddleClick() {
        guard let context else { return }
        willClose()
        BrowserTabMiddleClickAction.perform(on: row.id, in: context)
    }

    /// Closes a tab of the strip as closing it in the sidebar does.
    static func close(_ tabID: UUID, in space: SpaceModel, of model: BrowserRootModel) {
        model.browser.closeTab(tabID, in: space.id)
    }
}
