import SwiftUI

/// Blocking on the page's site, in its Space, as a toggle tile as wide as
/// Site Controls, like the page's other toggles: its shield fills Crest blue
/// while the site blocks, the line under its title names the level, and the
/// tile switches blocking for the site, which reloads the page. Its chevron
/// opens Ads and Trackers.
struct SiteControlsBlockingTile: View {
    let model: SiteControlsModel

    var body: some View {
        let blocking = model.contentBlocking
        let blocks = blocking?.blocks == true
        SiteControlsToggleTile(
            title: "Ads and trackers", symbol: blocks ? "checkmark.shield" : "shield.slash", isOn: blocks,
            state: state(blocking),
            isEnabled: blocking != nil && model.platform.canRun(.toggleContentBlocking),
            identifier: "site-control-blocking", command: .toggleContentBlocking, isWide: true,
            more: { model.open(.blocking) },
            toggle: { model.platform.run(.toggleContentBlocking) })
    }

    /// The level the site blocks at, or why it blocks nothing.
    private func state(_ blocking: SiteContentBlockingSwitch?) -> LocalizedStringResource {
        guard let blocking else { return "Off in this Space" }
        return blocking.blocks ? model.blockingLevelTitle : "Off for this site"
    }
}

/// The toggles that change the page, each showing its state: Reader,
/// Translate with a way into its options, and on a phone the site's desktop
/// version.
struct SiteControlsPageToggles: View {
    let model: SiteControlsModel

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        let translation = model.page.translation
        let readerIsOn = model.page.readerModeState.isActive
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: metrics.tileSpacing), count: metrics.toggleColumns),
            spacing: metrics.tileSpacing
        ) {
            SiteControlsToggleTile(
                title: "Reader", symbol: "doc.plaintext", isOn: readerIsOn,
                state: readerIsOn ? "On" : "Off", isEnabled: model.platform.canRun(.toggleReaderMode),
                identifier: "site-control-reader", command: .toggleReaderMode
            ) { model.platform.run(.toggleReaderMode) }
            SiteControlsToggleTile(
                title: "Translate", symbol: "translate", isOn: translation.isTranslated,
                state: readerIsOn
                    ? "Off while Reader is on"
                    : translation.isTranslated ? "\(translation.languageName(translation.targetID))" : "Off",
                isEnabled: !readerIsOn && model.platform.canRun(.toggleTranslationToolbar),
                identifier: "site-control-translate", more: { model.open(.translate) }
            ) {
                if translation.isTranslated { translation.showOriginal() } else { translation.start() }
            }
            if let isOn = model.platform.requestsDesktopSite {
                SiteControlsToggleTile(
                    title: "Desktop Site", symbol: "desktopcomputer", isOn: isOn, state: isOn ? "On" : "Off",
                    isEnabled: true, identifier: "site-control-desktop-site"
                ) { model.platform.toggleDesktopSite() }
            }
        }
    }
}

/// A toggle tile: its symbol in a circle that fills Crest blue while it is
/// on, its title over its state, and an optional chevron into its options.
/// Pressing the tile toggles it; one that cannot toggle now dims, and its
/// chevron still opens its options.
private struct SiteControlsToggleTile: View {
    let title: LocalizedStringResource
    let symbol: String
    let isOn: Bool
    let state: LocalizedStringResource
    let isEnabled: Bool
    let identifier: String
    /// The command that toggles the same, whose keys the tooltip shows.
    var command: BrowserCommand?
    /// Whether the tile is as wide as Site Controls, which stands its symbol
    /// beside its title even where tiles stack.
    var isWide = false
    var more: (() -> Void)?
    let toggle: () -> Void

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        Group {
            if metrics.stacksToggleTiles && !isWide {
                // A finger's tile: the symbol over the title and state, as
                // the Control Center's are, with the options chevron in its
                // corner.
                ZStack(alignment: .topTrailing) {
                    toggleButton {
                        VStack(alignment: .leading, spacing: 2) {
                            SiteControlsSymbolCircle(symbol: symbol, isOn: isOn)
                            Spacer(minLength: CrestSpacing.small)
                            titles
                        }
                        .padding(metrics.cardPadding - CrestSpacing.extraSmall)
                        .frame(maxWidth: .infinity, minHeight: metrics.toggleHeight, alignment: .leading)
                    }
                    if let more {
                        moreButton(more)
                            .frame(width: 40, height: 40)
                            .padding(metrics.cardInset)
                    }
                }
            } else {
                let height = isWide ? metrics.wideToggleHeight : metrics.toggleHeight
                HStack(spacing: 0) {
                    toggleButton {
                        HStack(spacing: CrestSpacing.small + 2) {
                            SiteControlsSymbolCircle(symbol: symbol, isOn: isOn)
                            titles
                        }
                        .padding(.leading, metrics.cardPadding - CrestSpacing.extraSmall)
                        .padding(.trailing, more == nil ? metrics.cardPadding - CrestSpacing.extraSmall : 0)
                        .frame(maxWidth: .infinity, minHeight: height)
                    }
                    if let more {
                        SiteControlsOptionsButton(
                            height: height, label: Text("\(String(localized: title)) Options"),
                            identifier: "\(identifier)-options", action: more)
                    }
                }
            }
        }
        .crestHoverSurface(cornerRadius: metrics.cardRadius)
        .siteControlsCard()
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(metrics.rowFont.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(state)
                .font(metrics.tileFont)
                .foregroundStyle(isOn ? CrestBrandTheme.accentText : .secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func toggleButton(@ViewBuilder label: () -> some View) -> some View {
        if let command {
            plainToggleButton(label: label).commandHelp(command, titled: String(localized: title))
        } else {
            plainToggleButton(label: label)
        }
    }

    private func plainToggleButton(@ViewBuilder label: () -> some View) -> some View {
        Button(action: toggle) {
            label()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : CrestOpacity.disabledControl + 0.13)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(state))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func moreButton(_ more: @escaping () -> Void) -> some View {
        Button(action: more) {
            CrestFormDisclosureChevron()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: metrics.rowRadius))
        .accessibilityLabel(Text("\(String(localized: title)) Options"))
        .accessibilityIdentifier("\(identifier)-options")
    }
}

/// A card's symbol in a circle, which fills Crest blue while what it stands
/// for is on or waits on the person.
struct SiteControlsSymbolCircle: View {
    let symbol: String
    let isOn: Bool

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: metrics.toggleSymbolSize * 0.46, weight: .semibold))
            .foregroundStyle(isOn ? Color.white : .primary)
            .frame(width: metrics.toggleSymbolSize, height: metrics.toggleSymbolSize)
            .background(isOn ? CrestBrandTheme.accent : CrestColor.chromeSurface, in: .circle)
            .accessibilityHidden(true)
    }
}

/// The chevron at a card's trailing edge that opens the card's page, past a
/// hairline, its hover surface just inside the card's corners.
private struct SiteControlsOptionsButton: View {
    let height: CGFloat
    let label: Text
    let identifier: String
    let action: () -> Void

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        HStack(spacing: 0) {
            Divider()
                .frame(height: height * 0.5)
            Button(action: action) {
                CrestFormDisclosureChevron()
                    .frame(width: 28, height: height - metrics.cardInset * 2)
                    .contentShape(.rect)
            }
            .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: metrics.rowRadius))
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
            .padding(metrics.cardInset)
        }
    }
}

/// The page's zoom: a full-width row with a stepper, whose value returns the
/// page to its actual size.
struct SiteControlsZoomRow: View {
    let model: SiteControlsModel

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        SiteControlsRowLabel(title: Text("Zoom"), symbol: "textformat.size") {
            HStack(spacing: 1) {
                stepperButton("minus", label: "Zoom Out", command: .zoomOut)
                Button {
                    model.platform.run(.actualSize)
                } label: {
                    Text(verbatim: model.zoomLabel)
                        .font(metrics.valueFont.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 50, minHeight: metrics.chipHeight - 2)
                        .contentShape(.capsule)
                }
                .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: (metrics.chipHeight - 2) / 2))
                .commandHelp(.actualSize)
                .accessibilityLabel(Text("Page zoom \(model.zoomLabel)"))
                .accessibilityHint("Returns the page to its actual size")
                stepperButton("plus", label: "Zoom In", command: .zoomIn)
            }
            .padding(.horizontal, 1)
            .background(CrestColor.chromeSurface, in: .capsule)
            .disabled(!model.canZoom)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Page Zoom")
        }
        .accessibilityIdentifier("site-control-zoom")
    }

    private func stepperButton(_ symbol: String, label: LocalizedStringResource, command: BrowserCommand) -> some View {
        Button {
            model.platform.run(command)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: metrics.glyphSize * 0.65, weight: .bold))
                .frame(width: metrics.chipHeight + 4, height: metrics.chipHeight - 2)
                .contentShape(.capsule)
        }
        .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: (metrics.chipHeight - 2) / 2))
        .disabled(!model.platform.canRun(command))
        .commandHelp(command, titled: String(localized: label))
        .accessibilityLabel(Text(label))
    }
}

/// The rows that show their value and open the rest: Permissions, Opens in
/// where there is more than one engine, Site Data, Downloads, Extensions
/// where the page's engine has them, and More Actions.
struct SiteControlsValueRows: View {
    let model: SiteControlsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.origin != nil {
                SiteControlsRow(
                    "Permissions", symbol: "hand.raised", value: model.permissionSummary,
                    compactValue: model.compactPermissionSummary
                ) {
                    model.open(.permissions)
                }
                .accessibilityIdentifier("site-control-permissions")
                #if os(macOS)
                    SiteControlsRow("Site Settings", symbol: "gearshape", value: nil) { model.open(.siteSettings) }
                        .accessibilityIdentifier("site-control-site-settings")
                #endif
            }
            if let engines = model.platform.engineChoice {
                SiteControlsEngineRow(choice: engines)
            }
            if model.host != nil {
                SiteControlsRow("Site Data", symbol: "externaldrive", value: nil) { model.open(.siteData) }
                    .accessibilityIdentifier("site-control-site-data")
            }
            SiteControlsRow("Downloads", symbol: "arrow.down.circle", value: model.downloadsSummary) {
                model.openDownloads()
            }
            .accessibilityIdentifier(downloadsIdentifier)
            if model.platform.offersExtensions {
                SiteControlsRow("Extensions", symbol: "puzzlepiece.extension") { model.open(.extensions) }
                    .accessibilityIdentifier("site-control-extensions")
            }
            SiteControlsRow("More Actions", symbol: "ellipsis.circle", value: "\(model.moreActions.count)") {
                model.isEditingActions = false
                model.open(.actions)
            }
            .accessibilityIdentifier("site-control-more-actions")
        }
    }

    /// The Downloads row's identifier, the one iPhone and iPad gave the
    /// menu's Downloads item before Site Controls.
    private var downloadsIdentifier: String {
        #if os(iOS) || os(visionOS)
            BrowserMobileAccessibilityID.pageActionsDownloads
        #else
            "site-control-downloads"
        #endif
    }
}

/// Which engine the site opens in, shown while the device registered more
/// than one: a menu of the engines, each with its mark, where choosing one
/// moves the page and keeps the site there, and the one-time move.
private struct SiteControlsEngineRow: View {
    let choice: SiteControlsEngineChoice

    @Environment(\.siteControlsMetrics) private var metrics

    var body: some View {
        SiteControlsRowLabel(title: Text("Opens in"), symbol: "arrow.triangle.swap") {
            Menu {
                Group {
                    Section("New Pages of This Site Open in") {
                        Picker(
                            "Opens in",
                            selection: Binding(
                                get: { choice.current },
                                set: { engine in
                                    guard engine != choice.current else { return }
                                    choice.remember(engine)
                                })
                        ) {
                            ForEach(choice.engines, id: \.self) { engine in
                                Label {
                                    Text(engine.title)
                                } icon: {
                                    BrowserSiteEngineMenuIcon(logo: choice.logo(engine))
                                }
                                .tag(engine)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    Divider()
                    ForEach(choice.engines.filter { $0 != choice.current }, id: \.self) { engine in
                        Button(
                            "Open This Page in \(String(localized: engine.title))", systemImage: "arrow.triangle.swap"
                        ) {
                            choice.move(engine)
                        }
                    }
                }
                .crestMenuActionLabelStyle()
            } label: {
                HStack(spacing: 5) {
                    BrowserSiteEngineMenuIcon(logo: choice.logo(choice.current))
                    Text(choice.current.title)
                        .font(metrics.valueFont)
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 7)
                .padding(.trailing, 5)
                .frame(height: metrics.chipHeight - 2)
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(CrestChromeButtonStyle(controlSize: nil, cornerRadius: 6))
            .fixedSize()
            .labelStyle(.titleAndIcon)
            .accessibilityLabel(Text("Opens in \(choice.current.title)"))
            .accessibilityIdentifier("site-engine-picker")
        }
    }
}
