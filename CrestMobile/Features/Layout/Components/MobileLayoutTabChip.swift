import SwiftUI

/// One tab, split, folder or pinned tab of the shown Space outside the
/// sidebar's list: a chip of a strip across a bar, or an icon in a rail or a
/// run of pinned tabs. A tap shows it, and a hold opens the menu its row has.
struct MobileLayoutTabChip: View {
    // MARK: - Types

    /// How a chip draws where it stands.
    enum Look {
        /// Its icon and its title, as wide as given.
        case titled(CGFloat)
        /// Its icon on a tab's ground.
        case icon
        /// Its icon alone, as pinned tabs stand in a bar.
        case pin

        // MARK: - Variables

        var width: CGFloat {
            switch self {
            case .titled(let width): width
            case .icon: MobileLayoutTabChip.height
            case .pin: MobileLayoutTabChip.pinWidth
            }
        }

        var showsTitle: Bool {
            guard case .titled = self else { return false }
            return true
        }

        var fillsAtRest: Bool {
            guard case .pin = self else { return true }
            return false
        }
    }

    // MARK: - Static Variables

    static let height: CGFloat = 40
    static let pinWidth: CGFloat = 42
    private static let iconSize: CGFloat = 20
    /// How far a title stands off the chip's edge and its icon.
    private static let titleInset: CGFloat = 10
    private static let titleSpacing: CGFloat = 6
    /// How many of a split's icons a chip shows, one over another where it has
    /// no title.
    private static let mostIcons = 3
    private static let closeSize = CGSize(width: 32, height: height)

    // MARK: - Variables

    let row: SidebarRow
    let list: BrowserSidebarListContext
    let look: Look
    let context: MobileLayoutPieceContext

    /// What the chip's menu changes now, in a popover over it.
    @State private var editedField: BrowserLayoutChipEdits.Field?
    /// The saved address the chip's menu asked to edit, or nil.
    @State private var addressEdit: BrowserSavedAddressEditPopover.Request?
    @State private var isConfirmingDeletion = false

    private var space: SpaceModel { list.space }
    private var tab: TabStateModel? { row.kind == .tab ? space.shownTab(row.id) : nil }
    private var folder: FolderStateModel? { row.kind == .folder ? space.folders.model(row.id) : nil }
    private var split: SplitGroupState? {
        guard row.kind == .split else { return nil }
        return space.splitGroups.first { $0.id == row.id } ?? .unchosen(row.id)
    }

    /// The tabs the chip stands for.
    private var tabIDs: [UUID] { context.tabs(of: row, in: space) }

    private var isShown: Bool { context.shows(row, in: space) }

    private var title: String {
        folder?.shownTitle ?? split?.shownTitle ?? tab?.shownTitle ?? ""
    }

    private var closesShownTab: Bool { look.showsTitle && row.kind == .tab && isShown }

    // MARK: - Actions - Drawing

    var body: some View {
        control
            .buttonStyle(.plain)
            .overlay(alignment: .trailing) { if closesShownTab { closeButton } }
            .modifier(
                BrowserTabAppearanceSurface(
                    appearance: BrowserDeviceAppearanceStore.shared.tabs, accent: context.accent, isPinned: false,
                    isSelected: isShown, isHovering: false, cornerRadius: CrestRadius.control)
            )
            .modifier(BrowserSelectedTabRowAppearance(isSelected: isShown))
            .background {
                if look.fillsAtRest, !isShown {
                    RoundedRectangle(cornerRadius: CrestRadius.control, style: .continuous)
                        .fill(CrestColor.quietChromeSurface)
                }
            }
            .frame(width: look.width)
            .accessibilityElement(children: .contain)
            .modifier(MobileLayoutChipEditor(edits: edits, field: $editedField))
            .modifier(
                BrowserSavedAddressEditPopover(tabID: row.id, request: $addressEdit) {
                    context.browser.setSavedAddress($0, for: row.id, matching: list.assignment)
                }
            )
            .background {
                if let folder {
                    Color.clear.modifier(
                        BrowserFolderDeletionDialog(
                            folder: folder, space: space, isPresented: $isConfirmingDeletion,
                            delete: {
                                _ = context.browser.deleteFolderAndContents(folder.id, matching: list.assignment)
                            }))
                }
            }
    }

    /// The chip itself: a folder opens a menu of its tabs, and anything else
    /// shows its page.
    @ViewBuilder private var control: some View {
        if let folder {
            Menu {
                Section { tabRows }
                Section { menu(of: .folder(folder.id)) }
            } label: {
                label
            }
            .menuStyle(.button)
            .menuOrder(.fixed)
            .menuIndicator(.hidden)
            .accessibilityLabel(Text(verbatim: title))
        } else {
            Button {
                if let first = row.members.first, !isShown { context.selectTab(first) }
            } label: {
                label
            }
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(isShown ? .isSelected : [])
            .contextMenu { if !context.isArranging { menu(of: subject) } }
        }
    }

    private var label: some View {
        HStack(spacing: Self.titleSpacing) {
            icon
            if look.showsTitle {
                Text(verbatim: title)
                    .font(CrestTypography.controlTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .browserTabResidency(isLoaded: tabIDs.contains(where: list.isLoaded) || folder != nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, look.showsTitle ? Self.titleInset : 0)
        .padding(.trailing, look.showsTitle ? (closesShownTab ? Self.closeSize.width : Self.titleInset) : 0)
        .frame(width: look.width, height: Self.height)
        .contentShape(.rect)
    }

    @ViewBuilder private var icon: some View {
        if let folder {
            BrowserFolderArtwork(symbol: folder.displaySymbol, color: folder.displayColor)
                .font(.system(size: Self.iconSize * 0.8))
                .frame(width: Self.iconSize, height: Self.iconSize)
                .accessibilityHidden(true)
        } else {
            let shown = row.members.prefix(look.showsTitle ? Self.mostIcons : Self.mostIcons - 1)
            HStack(spacing: look.showsTitle ? 2 : -Self.iconSize / 2) {
                ForEach(shown, id: \.self) { tabID in
                    if let tab = space.shownTab(tabID) {
                        TabStateFaviconView(
                            tab: tab, favicons: list.favicons, profileID: space.profileID, size: Self.iconSize
                        )
                        .browserTabResidency(isLoaded: list.isLoaded(tabID))
                    }
                }
            }
        }
    }

    private var closeButton: some View {
        Button("Close Tab", systemImage: "xmark") { context.close(row.id, in: space) }
            .labelStyle(.iconOnly)
            .font(CrestTypography.metadata.weight(.semibold))
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.closeSize))
    }

    // MARK: - Actions - Menus

    private var subject: BrowserSidebarMenuSubject {
        row.kind == .split ? .split(row.id, firstMemberID: row.members.first) : .tab(row.id)
    }

    /// The tab's own menu, which ends as every other in the layout does: a
    /// layout without any button has no other way to its editor.
    @ViewBuilder private func menu(of subject: BrowserSidebarMenuSubject) -> some View {
        BrowserSidebarMenu(
            subject: subject, context: list, assignment: list.assignment,
            editing: BrowserSidebarMenuEditing(
                rename: { editedField = .name }, changeIcon: { editedField = .icon },
                editAddress: { [tabID = row.id] in addressEdit = .init(tabID: tabID, address: $0) },
                changeColor: { editedField = .color }),
            confirmDeletion: folder == nil ? nil : { isConfirmingDeletion = true })
        MobileLayoutMenuEnding(context: context)
    }

    /// The tabs of a folder, each showing its page.
    private var tabRows: some View {
        ForEach(tabIDs, id: \.self) { tabID in
            if let tab = space.shownTab(tabID) {
                MobileLayoutTabMenuRow(tab: tab, list: list, context: context)
            }
        }
    }

    private var edits: BrowserLayoutChipEdits? {
        if let folder { return .folder(folder, in: space, of: context.browser) }
        if row.kind == .split { return .split(row.id, in: space, of: context.browser) }
        return tab.map { .tab($0, in: space, of: context.browser) }
    }
}
