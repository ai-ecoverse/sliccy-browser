import SwiftUI

/// How this device lays out its windows: a picture of each layout it keeps,
/// which opens the editor of the one in use, where the bar stands and, on a
/// phone, whether it leaves while a page scrolls.
struct BrowserPlatformLayoutSettingsSection: View {
    // MARK: - Static Variables

    /// Where Crest's own bar stands.
    private static let standardEdge = BarEdge.bottom

    /// The wide window the pictures are of, about an iPad's on its side.
    private static let wideWindow = CGSize(width: 1_100, height: 770)
    /// How wide the largest phone held upright draws its bar, so no button a
    /// phone shows is missing from the picture.
    private static let uprightRowWidth: Double = 420

    /// How far the pictures spread, so a wide tab keeps them side by side.
    private static let picturesWidth: CGFloat = 440

    // MARK: - Variables

    let core: CrestCore

    private let appearance = BrowserDeviceAppearanceStore.shared
    @Environment(\.customizeLayout) private var customizeLayout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.mobileBrowserIsOnClosedDisplay) private var isOnClosedDisplay

    private var device: MobileDeviceLayouts { .current(isOnClosedDisplay: isOnClosedDisplay) }

    /// The Space whose colors the pictures wear, or nil outside a browser
    /// window.
    private var space: SpaceModel? { customizeLayout?.model.browser.shownSpace }

    /// Large text needs the whole width for the words under a picture.
    private var picturesStand: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: CrestSpacing.extraLarge))
            : AnyLayout(HStackLayout(alignment: .top, spacing: CrestSpacing.medium))
    }

    /// The room the pictured bar is fitted to: a row as wide as its window last
    /// had, or a phone's held upright. One as wide as a wide window's is that of
    /// a phone on its side, or stands in the system's toolbars. A split on show
    /// has no part in the picture, and a phone that folds has its column there
    /// while it is open too.
    private var barFacts: BarFacts {
        let measured = customizeLayout?.model.bar.facts.flatMap {
            $0.rowWidth < Double(MobileBrowserPresentation.regularMinimumWidth) ? $0 : nil
        }
        let hasColumn = MobileFoldingDevice.shared.folds && appearance.fillsClosedDisplay
        return BarFacts(
            rowWidth: measured?.rowWidth ?? Self.uprightRowWidth, textScale: measured?.textScale ?? 1, splitRoom: 0,
            columnRoom: hasColumn ? MobileBrowserChromeLayout.closedDisplayColumnRoom : 0, sideRoom: nil)
    }

    private var barTitle: LocalizedStringKey {
        LocalizedStringKey(String(localized: device.barTitle))
    }

    private var hidingTitle: LocalizedStringKey {
        LocalizedStringKey(String(localized: SettingsItem.hidesBarWhileScrolling.title))
    }

    /// Where the bar stands, as the core holds it.
    private var edge: CrestSettingValue<BarEdge> {
        CrestSettingValue(
            Binding(get: { core.state.barLayout?.edge ?? Self.standardEdge }, set: move), default: Self.standardEdge)
    }

    private var hiding: CrestSettingValue<Bool> {
        CrestSettingValue(
            appearance.binding(appearance.hidesBarWhileScrolling) {
                SetAppearanceSwitch(choice: .hidesBarWhileScrolling, isOn: $0)
            }, default: DeviceAppearance.default.hidesBarWhileScrolling)
    }

    /// What the group's Reset puts back. A layout's own changes are its
    /// editor's to undo.
    private var settings: [CrestResettableSetting] {
        guard device.hasBar else { return [] }
        let edge = edge.resettable(barTitle)
        return device.hidesBarWhileScrolling ? [edge, hiding.resettable(hidingTitle)] : [edge]
    }

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
    }

    // MARK: - Body

    var body: some View {
        CrestSettingsGroup("Layout", settings: settings) {
            pictures
            if device.hasBar {
                CrestSettingRow(barTitle, setting: edge.resettable(barTitle)) {
                    Picker(barTitle, selection: edge.binding) {
                        Text("Top").tag(BarEdge.top)
                        Text("Bottom").tag(BarEdge.bottom)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("bar-edge")
                }
            }
            if device.hidesBarWhileScrolling {
                CrestSettingRow(hidingTitle, setting: hiding.resettable(hidingTitle)) {
                    Toggle(hidingTitle, isOn: hiding.binding)
                        .labelsHidden()
                        .crestAccessibilityIdentifier(SettingsItem.hidesBarWhileScrolling.accessibilityIdentifier)
                }
            }
        }
    }

    private var pictures: some View {
        picturesStand {
            ForEach(device.layouts, id: \.isWide, content: card)
        }
        .frame(maxWidth: Self.picturesWidth)
        .frame(maxWidth: .infinity)
        .padding(.vertical, CrestSpacing.small)
        // The line under the row would start at the first name otherwise.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }

    private func card(_ layout: MobileDeviceLayouts.Layout) -> some View {
        MobileLayoutSettingsCard(
            name: layout.name, way: way(to: layout), isSelected: device.layouts.count > 1 && isDrawn(layout),
            customize: { customizeLayout?() }
        ) {
            if layout.isWide { windowPicture } else { barPicture }
        }
        .disabled(!opensEditor(of: layout))
        .accessibilityIdentifier(layout.isWide ? "customize-window-layout" : "customize-bar-layout")
    }

    @ViewBuilder private var windowPicture: some View {
        if let layout = core.state.deviceLayout {
            MobileLayoutMiniature(
                layout: layout, look: appearance.openTabsLook, space: space, window: Self.wideWindow,
                columnAcross: ornamentEdge)
        } else {
            ground
        }
    }

    /// The side the layout counts visionOS's toolbar to, which is no part of
    /// the window pictured, or nil on any other device.
    private var ornamentEdge: LayoutEdge? {
        #if os(visionOS)
            appearance.sidebarOnRight ? .leading : .trailing
        #else
            nil
        #endif
    }

    /// The bar over its page, on the Space's colors as the other picture is.
    private var barPicture: some View {
        ground.overlay {
            let facts = barFacts
            if let layout = core.state.barLayout,
                let fitted = try? core.query(FitBar(layout: layout, facts: facts))
            {
                MobileBarMiniature(fitted: fitted, facts: facts)
            }
        }
        .modifier(SpaceColorScheme(space: space))
    }

    private var ground: some View {
        BrowserWindowAtmosphere(space: space)
            .aspectRatio(Self.wideWindow, contentMode: .fit)
    }

    // MARK: - Actions - Customizing

    /// Whether the window draws `layout` now. A narrow one whose sidebar floats
    /// over the page has no bar.
    private func isDrawn(_ layout: MobileDeviceLayouts.Layout) -> Bool {
        (layout.isWide ? customizeLayout?.editsWindow : customizeLayout?.editsBar) == true
    }

    /// What a person does first where the window doesn't draw `layout`, or nil
    /// where it does. A window of the right width that doesn't is a narrow one
    /// whose sidebar floats, which leaves it no bar.
    private func way(to layout: MobileDeviceLayouts.Layout) -> LocalizedStringResource? {
        guard let customizeLayout, !isDrawn(layout) else { return nil }
        return layout.isWide == customizeLayout.editsWindow ? "Dock the sidebar to customize it" : layout.way
    }

    /// Whether the window would show the editor of `layout`. It stays out of
    /// sight where the window doesn't draw that layout, over a locked Space,
    /// and until the core has said how the layout stands.
    private func opensEditor(of layout: MobileDeviceLayouts.Layout) -> Bool {
        guard let customizeLayout, isDrawn(layout), !customizeLayout.model.selectedSpaceIsLocked else { return false }
        return layout.isWide ? core.state.deviceLayout != nil : core.state.barLayout != nil
    }

    // MARK: - Actions - Moving

    /// Stands the bar on `edge`. The bar isn't in sight, so nothing asks
    /// whether everything in it fits there.
    private func move(to edge: BarEdge) {
        guard let layout = core.state.barLayout else { return }
        _ = try? core.send(
            ChangeBarLayout(edit: .moveBar(MoveBar(edge: edge)), facts: nil, expectedRevision: layout.revision))
    }
}
