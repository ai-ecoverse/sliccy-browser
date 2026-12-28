import SwiftUI

/// The Extensions button's list in a customized layout: every extension the
/// Space has, each running from its row, with its pin and its menu; Install
/// leading on a Chrome Web Store page; and Manage Extensions at its foot. The
/// layout's plate grows round it and folds it away. Running one opens its
/// popup under the button.
struct ChromiumExtensionsList: View {
    // MARK: - Static Variables

    static let rowHeight: CGFloat = 40
    static let footHeight: CGFloat = 40
    static let artworkSize: CGFloat = 24
    /// How far the rows stand inside the plate.
    static let inset: CGFloat = 4
    /// How far a row comes from as it settles into place.
    private static let settleDistance: CGFloat = 10

    // MARK: - Variables

    /// The Space whose extensions these are, in the read model.
    let space: SpaceModel
    /// The page of the Space's shown tab, which they run on.
    let page: ChromiumNativePage?
    let url: URL?
    /// Where the button that opened the list stands in its window.
    let control: CGRect
    /// Whether the list grows up from its button, so its rows come in from
    /// the foot.
    let growsUp: Bool
    /// Whether the rows show, as the plate stands grown.
    let showsRows: Bool
    /// Folds the list, then does what a row leads to.
    let close: (@escaping @MainActor () -> Void) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(BrowserExtensionSidePanelHost.self) private var sidePanel: BrowserExtensionSidePanelHost?

    private var store: ChromiumExtensionStore { ChromiumComposition.extensions }

    // MARK: - Actions - Presentation

    var body: some View {
        let actions = Self.actions(of: space, page: page)
        let installID = Self.installID(in: space, page: page, url: url)
        let count = actions.count + (installID == nil ? 0 : 1)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                if let installID {
                    installRow(installID)
                        .modifier(settling(order: growsUp ? count + 1 : 0))
                }
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    let order = index + (installID == nil ? 0 : 1)
                    ChromiumExtensionsListRow(
                        action: action,
                        run: { run(action) },
                        togglePinned: { store.togglePin(action, space: space.identity) },
                        presentMenu: { presentMenu(action, anchor: $0) }
                    )
                    .modifier(settling(order: growsUp ? count - order : order))
                }
            }
            .padding(.vertical, count == 0 ? 0 : Self.inset / 2)
            .padding(.horizontal, Self.inset)
            if count > 0 {
                Divider()
            }
            manageRow
                .modifier(settling(order: growsUp ? 0 : count + 1))
        }
    }

    /// Install Extension, on a Chrome Web Store page in a Space that may
    /// change its extensions.
    private func installRow(_ extensionID: String) -> some View {
        Button {
            guard let page else { return }
            close { store.install(extensionID, in: space.identity, anchor: page.surface) }
        } label: {
            label(Text("Install Extension…"), symbol: "plus.app")
                .foregroundStyle(CrestBrandTheme.accentText)
        }
        .buttonStyle(.plain)
    }

    private var manageRow: some View {
        Button {
            close { ChromiumComposition.openExtensionSettings() }
        } label: {
            label(Text("Manage Extensions…"), symbol: "gearshape")
                .foregroundStyle(.secondary)
                .padding(.horizontal, Self.inset)
        }
        .buttonStyle(.plain)
        .frame(height: Self.footHeight)
        .accessibilityIdentifier("layout-extensions-manage")
    }

    /// A row that leads elsewhere: its symbol where a row's artwork stands,
    /// and its title.
    private func label(_ title: Text, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(CrestTypography.compactControlGlyph)
                .frame(width: Self.artworkSize, height: Self.artworkSize)
            title
                .font(CrestTypography.label)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .frame(height: Self.rowHeight - Self.inset)
        .contentShape(Rectangle())
        .crestHoverSurface(cornerRadius: CrestRadius.compact)
        // Rows stand a row's height apart, their surfaces the inset apart.
        .padding(.vertical, Self.inset / 2)
    }

    /// A row coming in `order` rows from the button, and fading before the
    /// plate folds.
    private func settling(order: Int) -> ChromiumExtensionsListSettling {
        ChromiumExtensionsListSettling(
            shows: showsRows, order: order, distance: growsUp ? Self.settleDistance : -Self.settleDistance,
            reduceMotion: reduceMotion)
    }

    // MARK: - Actions - Extensions

    private func run(_ action: BrowserExtensionActionPresentation) {
        let anchor = buttonAnchor
        let page = page
        let space = space.identity
        close {
            if let page {
                page.runExtension(action.id, anchor: anchor)
            } else {
                ChromiumComposition.extensions.runPinned(action, space: space, anchor: anchor)
            }
        }
    }

    /// The list stays open under the menu, and folds only for an item that
    /// leads elsewhere.
    private func presentMenu(_ action: BrowserExtensionActionPresentation, anchor: BrowserExtensionPopupAnchor?) {
        store.presentMenu(
            action, space: space.identity, anchor: anchor,
            openSidePanel: page.flatMap { BrowserExtensionSidePanelHost.opener(action, page: $0, host: sidePanel) },
            closeSource: { close {} })
    }

    /// Where a popup opens: from the button that opened the list, as a
    /// pinned extension's opens from its cell.
    private var buttonAnchor: BrowserExtensionPopupAnchor? {
        guard let window = page?.surface.window ?? ChromiumComposition.activeNativeWindow else { return nil }
        let frame = CGRect(
            x: window.frame.minX + control.minX, y: window.frame.maxY - control.maxY,
            width: control.width, height: control.height)
        return BrowserExtensionPopupAnchor(screenFrame: frame, sourceWindow: window)
    }

    // MARK: - Static Actions

    /// Every extension the Space has: those acting on `page`, in Site
    /// Controls' order, then the pinned ones that don't, in their order.
    @MainActor static func actions(of space: SpaceModel, page: ChromiumNativePage?)
        -> [BrowserExtensionActionPresentation]
    {
        let store = ChromiumComposition.extensions
        let acting = page.map(store.siteControlActions(for:)) ?? []
        let listed = Set(acting.map(\.id))
        return acting + store.pinnedActions(for: space.identity, page: page).filter { !listed.contains($0.id) }
    }

    /// The extension `url` offers to install, where `space` may change its
    /// extensions and a page shows it.
    @MainActor static func installID(in space: SpaceModel, page: ChromiumNativePage?, url: URL?) -> String? {
        guard page != nil, ChromiumComposition.extensions.mayChange(space.identity) else { return nil }
        return ChromiumNativePage.webStoreExtensionID(url)
    }

    /// How tall the list stands with every row it holds.
    @MainActor static func height(of space: SpaceModel, page: ChromiumNativePage?, url: URL?) -> CGFloat {
        let count = actions(of: space, page: page).count + (installID(in: space, page: page, url: url) == nil ? 0 : 1)
        guard count > 0 else { return footHeight }
        return CGFloat(count) * rowHeight + inset + 1 + footHeight
    }
}

/// One extension as the Extensions list holds it: its artwork and name,
/// running from the row, then its pin and its menu.
private struct ChromiumExtensionsListRow: View {
    // MARK: - Static Variables

    private static let controlSize = CGSize(width: 26, height: 26)

    // MARK: - Variables

    let action: BrowserExtensionActionPresentation
    let run: () -> Void
    let togglePinned: () -> Void
    let presentMenu: (BrowserExtensionPopupAnchor?) -> Void

    @State private var menuAnchor: BrowserExtensionPopupAnchor?

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: 2) {
            Button(action: run) {
                HStack(spacing: 10) {
                    BrowserExtensionActionArtwork(action: action, glyphSize: ChromiumExtensionsList.artworkSize)
                    Text(verbatim: action.displayName)
                        .font(CrestTypography.label)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 8)
                .frame(height: ChromiumExtensionsList.rowHeight - ChromiumExtensionsList.inset)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!action.isEnabled || action.isLoading)
            .overlay { BrowserExtensionContextMenuTrigger(presentMenu: presentMenu) }
            Button(action: togglePinned) {
                Image(systemName: action.isPinned ? "pin.fill" : "pin")
                    .foregroundStyle(action.isPinned ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.controlSize))
            .help(action.isPinned ? Text("Unpin Extension") : Text("Pin Extension"))
            .accessibilityLabel(action.isPinned ? Text("Unpin Extension") : Text("Pin Extension"))
            Button {
                presentMenu(menuAnchor)
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: Self.controlSize))
            .background { BrowserExtensionPopupAnchorReader(popupAnchor: $menuAnchor) }
            .help(Text("More"))
            .padding(.trailing, 4)
        }
        .crestHoverSurface(cornerRadius: CrestRadius.compact)
        // Rows stand a row's height apart, their surfaces the inset apart.
        .padding(.vertical, ChromiumExtensionsList.inset / 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("layout-extension-row-\(action.id)")
    }
}

/// A row of the Extensions list coming in after the plate, nearest the
/// button first, and fading before it folds back, as the Space Selector's
/// rows do.
private struct ChromiumExtensionsListSettling: ViewModifier {
    let shows: Bool
    let order: Int
    /// How far the row comes from along the list.
    let distance: CGFloat
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shows ? 1 : 0)
            .offset(y: shows || reduceMotion ? 0 : distance)
            .animation(
                shows
                    ? (reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.plateRowIn(order + 2))
                    : CrestMotion.plateRowsOut,
                value: shows)
    }
}
