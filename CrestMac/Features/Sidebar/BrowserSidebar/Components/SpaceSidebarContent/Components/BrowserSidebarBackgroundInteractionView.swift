import SwiftUI

struct BrowserSidebarBackgroundInteractionView: View {
    let editSpace: () -> Void
    /// Collapses every open folder of the sidebar's Space.
    let collapseAllFolders: () -> Void
    /// Whether the Space has a folder open to collapse.
    let canCollapseAllFolders: () -> Bool
    let createSpace: (() -> Void)?
    /// Adds a Sub-Space after the sidebar's Space, where its window may.
    let createSubSpace: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserInteractionCapabilities) private var capabilities
    @Environment(\.browserLayoutSpaceParts) private var layoutParts
    @Environment(\.browserWindowCommands) private var windowCommands

    /// What customizes the layout the sidebar stands in; nil where it stands
    /// in none, as on the Space manager's cards.
    var layoutCommands: BrowserCommandActions? {
        layoutParts == nil ? nil : windowCommands?.actions
    }

    var body: some View {
        // Dragging the empty sidebar moves the window, where the shell lets
        // it. Its double-click opens a new tab
        // (`BrowserSidebarEmptySpaceNewTabGesture`) rather than acting as the
        // title bar, as it has since Crest offered it.
        Color.clear
            .contentShape(.rect)
            .gesture(WindowDragGesture(), isEnabled: capabilities.movesWindowFromEmptySpace)
            .allowsWindowActivationEvents()
            .contextMenu {
                ForEach(BrowserSidebarBackgroundAction.all.filter { $0.isOffered(on: self) }) { action in
                    if action.startsGroup {
                        Divider()
                    }
                    Button(action.title, systemImage: action.symbol) {
                        withAnimation(
                            action.animatesSidebar ? CrestMotion.disclosure.unlessReducingMotion(reduceMotion) : nil
                        ) {
                            action.perform(on: self)
                        }
                    }
                    .disabled(!action.isEnabled(on: self))
                }
                .crestMenuActionLabelStyle()
            }
            .accessibilityLabel("Sidebar background")
            .accessibilityHint(
                capabilities.movesWindowFromEmptySpace
                    ? "Drag to move the window or open Space actions" : "Open Space actions")
    }
}
