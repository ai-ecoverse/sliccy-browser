import SwiftUI

/// The core's two Appearance pages in the Apple form's existing inline disclosure.
struct BrowserSettingsAppearanceGroups: View {
    // MARK: - Variables

    private let core: CrestCore
    let space: BrowserSpaceAppearance?
    let showsInlinePreviews: Bool
    @Binding var showsMore: Bool

    @State private var primary: BrowserSettingsPagePresenter
    @State private var more: BrowserSettingsPagePresenter
    @Environment(\.browserSettingsUsesLiveSidebar) private var usesLiveSidebar
    @Environment(\.browserTabPreviewHosting) private var previewHosting

    // MARK: - Initializers

    init(browser: BrowserStore, space: BrowserSpaceAppearance?, showsInlinePreviews: Bool, showsMore: Binding<Bool>) {
        core = browser.core
        self.space = space
        self.showsInlinePreviews = showsInlinePreviews
        _showsMore = showsMore
        _primary = State(
            initialValue: BrowserSettingsPagePresenter(
                core: browser.core,
                question: SettingsPageContent(
                    destination: .lookAndFeel, workspaceID: browser.family.workspaceID,
                    systemFeatures: [], windowID: browser.windowID
                )
            ))
        _more = State(
            initialValue: BrowserSettingsPagePresenter(
                core: browser.core,
                question: SettingsPageContent(
                    destination: .moreCustomization, workspaceID: browser.family.workspaceID,
                    systemFeatures: [], windowID: browser.windowID
                )
            ))
    }

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserPlatformLayoutSettingsSection(core: core)
        ForEach(primarySections, id: \.section) { section in
            primaryGroup(section)
        }
        if showsMore {
            ForEach(more.content?.sections ?? [], id: \.section) { section in
                group(section, presenter: more)
            }
        }
        if primary.content?.sections.contains(where: { $0.section == .lookAndFeelReset }) == true {
            BrowserPlatformLookAndFeelResetSection(resetAppearance: {
                primary.send(ResetDeviceAppearance())
            })
        }
    }

    private var primarySections: [SettingsPageSection] {
        var sections = (primary.content?.sections ?? []).filter {
            ![SettingsSection.lookAndFeelPreview, .lookAndFeelReset].contains($0.section)
        }
        if !usesLiveSidebar,
            let pageIndex = sections.firstIndex(where: { $0.section == .page }),
            let windowIndex = sections.firstIndex(where: { $0.section == .window }),
            pageIndex > windowIndex
        {
            let page = sections.remove(at: pageIndex)
            sections.insert(page, at: windowIndex + 1)
        }
        if previewHosting == nil {
            sections.removeAll { [.hoverPreviews, .holdPreviews].contains($0.section) }
        }
        return sections
    }

    @ViewBuilder
    private func primaryGroup(_ section: SettingsPageSection) -> some View {
        switch section.section {
        case .addressBar:
            BrowserPlatformAddressBarSettingsSection()
        case .tabsAndPins:
            BrowserPlatformOpenTabsSettingsSection(paint: space?.look.paint)
            group(section, presenter: primary)
        case .spaceIcons:
            BrowserSpaceIconsAppearanceGroup()
        case .appIcon:
            BrowserPlatformAppIconSettingsSection()
        case .moreCustomization:
            BrowserMoreCustomizationHeader(isExpanded: $showsMore)
        default:
            group(section, presenter: primary)
        }
    }

    private func group(_ section: SettingsPageSection, presenter: BrowserSettingsPagePresenter) -> some View {
        let title = LocalizedStringKey(section.title ?? "")
        return CrestSettingsGroup(
            title,
            settings: [
                CrestResettableSetting(title: title, isDefault: section.reset == nil) {
                    if let reset = section.reset { presenter.commit(reset) }
                }
            ],
            footnote: section.footer.map { LocalizedStringKey($0) }
        ) {
            if showsInlinePreviews, let focus = previewFocus(section.section) {
                BrowserLookAndFeelPreview(space: space, focus: focus)
            }
        } content: {
            ForEach(section.rows, id: \.item) { row in
                BrowserSettingsControlView(
                    row: row, presenter: presenter,
                    surfaces: BrowserSettingsSurfaceViews(appearanceAccentView: accent),
                    openDestination: { _ in }, openSpace: nil
                )
            }
        }
    }

    private func previewFocus(_ section: SettingsSection) -> BrowserLookAndFeelPreviewFocus? {
        let previews: [SettingsSection: BrowserLookAndFeelPreviewFocus] = [
            .window: .window, .page: .page, .tabsAndPins: .tabs, .addressField: .addressField, .folders: .folders,
        ]
        return previews[section]
    }

    private var accent: BrowserAppearanceAccentRow {
        let appearance = BrowserDeviceAppearanceStore.shared
        let color = Binding<BrandColor?>(
            get: { appearance.tabs.color ?? appearance.address.color },
            set: { primary.send(SetAppearanceAccent(value: $0)) }
        )
        return BrowserAppearanceAccentRow(
            color: CrestSettingValue(color),
            fallback: space?.look.paint.primary ?? SpaceBranding.fallbackColor,
            identifier: "follows-space-accent"
        )
    }
}
