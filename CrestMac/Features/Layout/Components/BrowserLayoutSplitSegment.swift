import SwiftUI

/// One tab of a split in the tab strip.
struct BrowserLayoutSplitSegment: View {
    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let tab: TabStateModel
    let isRail: Bool
    let isFocused: Bool
    var glidesSelection = false
    /// Whether the segment has room for its title.
    var showsTitle = true
    /// How tall the segment draws, or nil for its own height.
    var height: CGFloat?
    var willClose: () -> Void = {}
    var didChoose: () -> Void = {}

    @Environment(\.browserLayoutSelection) private var selection
    @State private var isHovering = false
    /// Whether the pointer is on the Close button, whose tooltip then shows
    /// alone.
    @State private var isHoveringClose = false
    /// What the segment's menu is changing of its tab, in a popover.
    @State private var editedField: BrowserLayoutChipEdits.Field?
    /// The saved address the segment's menu asked to edit, or nil.
    @State private var addressEdit: BrowserSavedAddressEditPopover.Request?
    /// Where the segment stands, which its popovers open from.
    @State private var opening = BrowserLayoutAnchor()

    // MARK: - Actions - Presentation

    var body: some View {
        let context = context
        let isLoaded = context?.isLoaded(tab.id) ?? true
        let title = tab.shownTitle(in: isLoaded ? model.browser.core.state : nil)
        Button(action: focus) {
            HStack(spacing: 5) {
                TabStateFaviconView(
                    tab: tab, favicons: model.browser.core.state.favicons, profileID: space.profileID, size: 16
                )
                // A narrow shown tab's favicon gives way to Close under the
                // pointer.
                .opacity(showsClose && !isTitled ? 0 : 1)
                .browserTabResidency(isLoaded: isLoaded)
                if isTitled {
                    Text(verbatim: title)
                        .font(.system(size: 12, weight: look.readsSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .browserTabResidency(isLoaded: isLoaded)
                        .padding(.trailing, showsClose ? 16 : 0)
                }
            }
            .padding(.horizontal, isTitled ? 6 : 0)
            .frame(maxWidth: isRail ? nil : .infinity, alignment: isTitled ? .leading : .center)
            .frame(width: isRail ? 28 : nil, height: height ?? (isRail ? 28 : 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: isTitled ? .trailing : .center) {
            if showsClose {
                BrowserLayoutChipClose(
                    size: 16, closesShownTab: isFocused, isHovering: $isHoveringClose, close: close
                )
                .padding(.trailing, isTitled ? 3 : 0)
            }
        }
        .modifier(
            BrowserLayoutChipSurface(
                space: space, selectionTabIDs: selectionTabIDs, isSelected: isFocused, isHovering: isHovering)
        )
        .onHover { isHovering = $0 }
        .help(Text(verbatim: isHoveringClose ? "" : title))
        .background { BrowserLayoutAnchorHost(anchor: opening) }
        .modifier(
            BrowserLayoutChipEditor(
                edits: .tab(tab, in: space, of: model.browser), field: $editedField, anchor: opening)
        )
        .modifier(
            BrowserSavedAddressEditPopover(tabID: tab.id, request: $addressEdit, macArrowEdge: opening.openingEdge) {
                model.browser.setSavedAddress($0, for: tab.id, matching: BrowserSpaceRuntimeAssignment(space: space))
            }
        )
        .modifier(BrowserPlatformRowAuxiliaryClickModifier(perform: dismissFromMiddleClick))
        .contextMenu { menu(context) }
        .accessibilityLabel(Text(verbatim: title))
    }

    /// What the segment draws of the selection: what the window's selection
    /// on its way says, or all of it where the segment is the split's shown
    /// tab.
    private var look: BrowserSidebarRowLook {
        BrowserLayoutChipSurface.look(of: selectionTabIDs, isSelected: isFocused, in: selection)
    }

    /// The tab, where the segment wears the window's selection.
    private var selectionTabIDs: [UUID] { glidesSelection ? [tab.id] : [] }

    private var isTitled: Bool { !isRail && showsTitle }

    /// Whether the segment offers Close under the pointer: with its title,
    /// or as the split's shown tab.
    private var showsClose: Bool { isHovering && !isRail && (showsTitle || isFocused) }

    /// What the tab's row knows and acts through in the sidebar.
    private var context: BrowserSidebarListContext? {
        model.browser.windowModel.map {
            .layout(of: space, window: $0, in: model, interaction: model.sidebarInteraction)
        }
    }

    /// The menu the tab's row offers in the sidebar, which steps it along
    /// the split or takes it out.
    @ViewBuilder private func menu(_ context: BrowserSidebarListContext?) -> some View {
        if let context {
            BrowserSidebarMenu(
                subject: .tab(tab.id), context: context, assignment: BrowserSpaceRuntimeAssignment(space: space),
                editing: BrowserSidebarMenuEditing(
                    rename: { editedField = .name }, changeIcon: { editedField = .icon },
                    editAddress: { [tabID = tab.id] in addressEdit = .init(tabID: tabID, address: $0) }))
        }
    }

    // MARK: - Actions - Choosing

    private func focus() {
        // A press that lifted the split, or let go of a lift, chooses nothing.
        guard !model.sidebarInteraction.sidebarReorderState.suppressesActivation else { return }
        model.browser.selectTab(tab.id)
        model.pages.select()
        didChoose()
    }

    private func close() {
        willClose()
        BrowserLayoutTabChip.close(tab.id, in: space, of: model)
    }

    /// Puts the tab away as a middle click on its row in the sidebar does.
    private func dismissFromMiddleClick() {
        guard let context else { return }
        willClose()
        BrowserTabMiddleClickAction.perform(on: tab.id, in: context)
    }
}
