import AppKit
import SwiftUI

/// The Mac sidebar's saved and current tabs, in the native list.
///
/// SwiftUI hands the list what it draws from, its environment included, and
/// measures where the list lies in the window; the list does the rest. The
/// space below the last row goes to `background`, which is what makes the
/// empty sidebar draggable and right-clickable.
struct SidebarListPane<Background: View>: View {
    // MARK: - Variables

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction

    let context: BrowserSidebarListContext
    let tabListHover: BrowserSidebarTabListHover
    let openNewTab: () -> Void
    /// Where the list says what the rows, and the pinned tiles above them,
    /// draw of the selection it moves between them.
    let selectionStage: BrowserSidebarSelectionStage
    @ViewBuilder let background: () -> Background

    @State private var link = SidebarListLink()

    var body: some View {
        SidebarListRepresentable(
            list: context, interaction: sidebarInteraction, tabListHover: tabListHover, openNewTab: openNewTab,
            selectionStage: selectionStage,
            background: background().frame(maxWidth: .infinity, maxHeight: .infinity), link: link
        )
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: BrowserSidebarReorderSpace.globalSpace)
        } action: { frame in
            link.viewport = frame
            link.view?.viewportFrame = frame
        }
    }
}

/// Where the SwiftUI side finds the list it measures for.
@MainActor
private final class SidebarListLink {
    // MARK: - Variables

    weak var view: SidebarListView?
    var viewport = CGRect.zero
}

private struct SidebarListRepresentable<Background: View>: NSViewRepresentable {
    // MARK: - Types

    /// Hosts what lies under the list's last row.
    @MainActor
    final class Coordinator {
        var background: NSHostingView<SidebarListHostedView<Background>>?
    }

    // MARK: - Variables

    let list: BrowserSidebarListContext
    let interaction: BrowserSidebarInteractionState
    let tabListHover: BrowserSidebarTabListHover
    let openNewTab: () -> Void
    let selectionStage: BrowserSidebarSelectionStage
    let background: Background
    let link: SidebarListLink

    // MARK: - Actions - Hosting

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SidebarListView {
        let view = SidebarListView(stage: selectionStage)
        link.view = view
        view.viewportFrame = link.viewport
        let host = NSHostingView(rootView: SidebarListHostedView(content: background, environment: context.environment))
        host.sizingOptions = []
        host.safeAreaRegions = []
        context.coordinator.background = host
        view.background = host
        return view
    }

    func updateNSView(_ view: SidebarListView, context: Context) {
        view.update(
            SidebarListView.Configuration(
                context: list, environment: context.environment, interaction: interaction,
                tabListHover: tabListHover, openNewTab: openNewTab))
        context.coordinator.background?.rootView = SidebarListHostedView(
            content: background, environment: context.environment)
    }

    /// Takes whatever room the sidebar gives it, so SwiftUI never asks
    /// AppKit to fit the list's rows, which would weigh every row's views.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SidebarListView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    static func dismantleNSView(_ view: SidebarListView, coordinator: Coordinator) {
        view.disconnect()
        coordinator.background = nil
    }
}
