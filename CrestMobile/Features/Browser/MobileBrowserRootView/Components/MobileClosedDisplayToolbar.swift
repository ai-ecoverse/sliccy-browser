import SwiftUI

/// The page's toolbar on the closed iPhone Duo while pages fill that display: a
/// chevron under the camera, and the buttons the bar's layout keeps in its
/// column above it once they are out. Docked buttons have no chevron: they stay
/// out until the dock button frees them.
///
/// The chevron is one item in and out and stays last in the column, so iOS
/// carries its glass into the groups that come in before it. A different item
/// for each state would only fade.
struct MobileClosedDisplayToolbar: ToolbarContent {
    // MARK: - Types

    /// Neighbouring buttons that share a piece of the column's glass. The
    /// toolbar keeps what an item first held for as long as the item has the
    /// same identity, so a group is known by its buttons.
    private struct ButtonGroup: Identifiable {
        /// Which of the column's groups this is, from the top.
        let place: Int
        let pieces: [BarPiece]

        var id: [BarPiece] { pieces }

        /// How long the group stays in a column short of room: the lower it
        /// stands, the sooner it goes.
        var rank: MobileBrowserControlPlacement.Rank {
            MobileBrowserControlPlacement.Rank(stepsBelowHighest: place + 1)
        }
    }

    // MARK: - Variables

    /// The bar's buttons and what they act on, or nil while the core has no
    /// bar, which leaves the column its own two buttons.
    let context: MobileBarContext?
    let placement: MobileBrowserControlPlacement
    /// Whether the column stands at the display's right, whichever way the
    /// language reads.
    let isOnRight: Bool
    /// Whether a Peek, a Quick Window or the address bar's palette covers the
    /// page the tools act on.
    let pageIsCovered: Bool
    let toggle: () -> Void
    let toggleDock: () -> Void

    private var toggleTitle: LocalizedStringResource {
        placement.showsPageTools ? "Hide Page Tools" : "Show Page Tools"
    }

    private var dockTitle: LocalizedStringResource {
        placement.pageRunsUnderToolbar ? "Dock Toolbar" : "Undock Toolbar"
    }

    /// The column's buttons, as they share its glass.
    private var groups: [ButtonGroup] {
        (context?.fitted.columnGroups ?? []).enumerated().map { ButtonGroup(place: $0.offset, pieces: $0.element) }
    }

    /// Whether the bar's editor has the column, which draws it itself then.
    private var isEditing: Bool { context?.bar.editing.isActive == true }

    var body: some ToolbarContent {
        if placement.showsPageTools, !isEditing {
            ForEach(groups) { group in
                ToolbarItemGroup(placement: placement.pageControlsPlacement) {
                    if let context {
                        ForEach(group.pieces, id: \.self) { piece in
                            MobileBarToolbarPiece(piece: piece, context: context)
                                .disabled(pageIsCovered)
                        }
                    }
                }
                .collapsing(at: group.rank)
                // visionOS has no such display, and no spacer.
                #if !os(visionOS)
                    ToolbarSpacer(.fixed, placement: placement.pageControlsPlacement)
                #endif
            }
            ToolbarItem(placement: placement.pageControlsPlacement) {
                Button(dockTitle, systemImage: isOnRight ? "sidebar.right" : "sidebar.left", action: toggleDock)
                    .disabled(pageIsCovered)
                    .accessibilityIdentifier(BrowserMobileAccessibilityID.pageToolsDock)
            }
            .collapsing(at: .navigation)
        }
        if placement.pageRunsUnderToolbar, !isEditing {
            ToolbarItem(placement: placement.pageControlsPlacement) {
                Button(
                    toggleTitle, systemImage: placement.showsPageTools ? "chevron.up" : "chevron.down", action: toggle
                )
                .contentTransition(.symbolEffect(.replace))
                .disabled(pageIsCovered)
                .accessibilityIdentifier(BrowserMobileAccessibilityID.pageToolsToggle)
            }
            .collapsing(at: .navigation)
        }
    }
}

extension BarFitted {
    // MARK: - Actions - Reading

    /// The column's buttons, as they share its glass, from the top.
    var columnGroups: [[BarPiece]] {
        column.reduce(into: []) { groups, piece in
            if groups.isEmpty || columnStarts.contains(piece) {
                groups.append([piece])
            } else {
                groups[groups.count - 1].append(piece)
            }
        }
    }
}
