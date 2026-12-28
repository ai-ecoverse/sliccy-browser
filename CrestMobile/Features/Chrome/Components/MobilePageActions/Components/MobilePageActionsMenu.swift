import SwiftUI

/// The control that opens Site Controls for the page the window shows: a
/// sheet on iPhone and in a narrow iPad window, a popover in a wide one. A
/// permission request never opens them: it waits at their top, and the
/// control wears a mark until the person opens them and answers, or closes
/// them over it, which dismisses it. The control wears the same mark while a
/// pop-up waits on the person, and the new downloads badge.
struct MobilePageActionsMenu: View {
    // MARK: - Static Variables

    /// The dot that says a permission request or a blocked pop-up waits, at
    /// the glyph's top trailing corner.
    private static let noticeDotSize: CGFloat = 7
    private static let noticeDotOffset = CGSize(width: 3, height: -3)
    /// Where the new downloads badge sits over the glyph's top trailing
    /// corner.
    private static let badgeOffset = CGSize(width: 9, height: -7)

    // MARK: - Variables

    let browser: BrowserStore
    let pages: MobileSelectedPageActionPort
    let systemImage: String
    var downloadsAccess: MobileDownloadsMenuAccess? = nil
    var hideToolbar: (() -> Void)? = nil
    var controlSize = CGSize(width: CrestLayout.minimumHitTarget, height: CrestLayout.minimumHitTarget)
    /// The glyph's color while nothing waits on the person, as the controls
    /// beside it have it.
    var ink = Color.secondary
    /// Whether the menu is a toolbar item, whose label the system draws so a
    /// side toolbar can stand it on end with the others.
    var isToolbarItem = false

    /// Where the menu's control sits in the window.
    @State private var frame: CGRect?
    @State private var showsSiteControls = false
    @Environment(\.mobileBrowserCommandContext) private var commands
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        if isToolbarItem {
            menu {
                Label("Page Actions", systemImage: systemImage)
            }
            .badge(toolbarBadge)
        } else {
            menu {
                chromeLabel
            }
            .labelStyle(.titleAndIcon)
            .tint(.primary)
            .menuStyle(.button)
            .buttonStyle(.plain)
        }
    }

    // MARK: - Actions - Presentation

    private func menu(@ViewBuilder label: () -> some View) -> some View {
        Button {
            showsSiteControls = pages.activePage != nil
        } label: {
            label()
        }
        .disabled(pages.activePage == nil)
        .crestPopover(isPresented: presentation, arrowEdge: .top) {
            if let page = pages.activePage {
                MobileSiteControlsContent(
                    browser: browser, pages: pages, page: page, commands: commands, source: frame,
                    hideToolbar: hideToolbar, downloadsAccess: downloadsAccess,
                    usesSheet: horizontalSizeClass != .regular,
                    dismiss: { presentation.wrappedValue = false })
            }
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            self.frame = frame
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityIdentifier(BrowserMobileAccessibilityID.pageActionsMenu)
        .pagePermissionHost(pages.activePage?.sitePermissionRequests)
        .preference(key: MobileSiteControlsHoldsSidebarKey.self, value: showsSiteControls)
    }

    /// Whether a site's permission request waits at the top of Site Controls.
    private var waitsOnPermission: Bool {
        pages.activePage?.sitePermissionRequests.current != nil
    }

    /// Whether something waits on the person in Site Controls: a permission
    /// request or a blocked pop-up.
    private var waits: Bool {
        waitsOnPermission || pages.blockedPopupNotice != nil
    }

    /// The system's badge on the toolbar item, whose content the bar draws in
    /// its own style and clips: a mark while a permission request waits,
    /// otherwise the new downloads.
    private var toolbarBadge: Text? {
        if waitsOnPermission { return Text(verbatim: "!") }
        guard let count = downloadsAccess?.newItemCount, count > 0 else { return nil }
        return Text(count, format: .number)
    }

    /// Whether Site Controls show. Closing them over a waiting request
    /// dismisses the request.
    private var presentation: Binding<Bool> {
        Binding {
            showsSiteControls
        } set: { isPresented in
            if !isPresented, let requests = pages.activePage?.sitePermissionRequests, requests.current != nil {
                requests.cancelAll()
            }
            showsSiteControls = isPresented
        }
    }

    private var chromeLabel: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: systemImage)
                .font(CrestTypography.compactControlGlyph)
                .foregroundStyle(waits ? CrestColor.warning : ink)
            if waits {
                Circle()
                    .fill(CrestColor.warning)
                    .frame(width: Self.noticeDotSize, height: Self.noticeDotSize)
                    .offset(Self.noticeDotOffset)
                    .accessibilityHidden(true)
            }
            if let downloadsAccess, downloadsAccess.newItemCount > 0 {
                BrowserUtilityNotificationBadge(
                    count: downloadsAccess.newItemCount,
                    tint: CrestBrandTheme.accent,
                    progress: downloadsAccess.activeProgress
                )
                .offset(Self.badgeOffset)
            }
        }
        .frame(width: controlSize.width, height: controlSize.height)
        .contentShape(.rect)
    }

    // MARK: - Actions - Accessibility

    private var accessibilityLabel: String {
        var label =
            if waitsOnPermission {
                String(localized: "Page Actions, permission request waiting")
            } else {
                pages.blockedPopupNotice?.chromeAccessibilityLabel(surfaceName: "Page Actions")
                    ?? String(localized: "Page Actions")
            }
        if let downloadsAccess, downloadsAccess.newItemCount > 0 {
            label += ", \(downloadsAccess.unreadAccessibilityValue)"
        }
        return label
    }

    private var accessibilityHint: String {
        guard !waitsOnPermission, pages.blockedPopupNotice != nil else {
            return String(localized: "Opens controls for this webpage")
        }
        return String(localized: "Opens the Automatic Pop-ups permission and retry guidance")
    }
}

struct MobileDownloadsMenuAccess {
    let newItemCount: Int
    let activeProgress: Double?
    let open: @MainActor () -> Void

    var unreadAccessibilityValue: String {
        String(localized: "\(newItemCount) new downloads")
    }
}
