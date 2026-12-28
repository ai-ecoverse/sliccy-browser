import SwiftUI

/// The button at the end of a bar's row that holds what found no room in it.
struct MobileLayoutMoreButton: View {
    // MARK: - Variables

    let pieces: [LayoutPiece]
    let context: MobileLayoutPieceContext

    @Environment(\.mobileBrowserCommandContext) private var commands
    @State private var showsSiteControls = false
    /// Where the button lies in the window, which a share sheet its menu or
    /// Site Controls open points at.
    @State private var frame: CGRect?

    var body: some View {
        let requests = holdsSiteControls ? context.pageActions?.activePage?.sitePermissionRequests : nil
        Menu {
            ForEach(pieces) { piece in
                MobileLayoutPieceView(piece: piece, form: .menu, context: rows)
            }
            .crestMenuActionLabelStyle()
            MobileLayoutMenuEnding(context: context)
        } label: {
            Label {
                Text("More")
            } icon: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(
                        requests?.current == nil ? AnyShapeStyle(.foreground) : AnyShapeStyle(CrestColor.warning))
            }
        }
        .menuStyle(.button)
        .menuOrder(.fixed)
        .menuIndicator(.hidden)
        .modifier(MobileLayoutButtonLook(form: .bar))
        // A page asks for a permission where its Site Controls are.
        .pagePermissionHost(requests)
        .crestPopover(isPresented: siteControls, arrowEdge: .top) {
            if let pages = context.pageActions, let page = pages.activePage {
                MobileSiteControlsContent(
                    browser: context.browser, pages: pages, page: page, commands: commands, source: frame,
                    hideToolbar: nil, downloadsAccess: nil, usesSheet: false,
                    dismiss: { siteControls.wrappedValue = false })
            }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: {
            frame = $0
        }
    }

    // MARK: - Actions - Reading

    private var holdsSiteControls: Bool { pieces.flatMap(\.buttons).contains { $0.command == .showSiteControls } }

    /// Whether Site Controls show. Closing them over a waiting request
    /// dismisses the request, as closing them from their own button does.
    private var siteControls: Binding<Bool> {
        Binding {
            showsSiteControls
        } set: { isPresented in
            if !isPresented, let requests = context.pageActions?.activePage?.sitePermissionRequests,
                requests.current != nil
            {
                requests.cancelAll()
            }
            showsSiteControls = isPresented
        }
    }

    /// What the menu's rows act on, whose Site Controls open from this button
    /// once the menu has closed.
    private var rows: MobileLayoutPieceContext {
        var rows = context
        rows.menuFrame = frame
        rows.openSiteControls = { showsSiteControls = true }
        return rows
    }
}
