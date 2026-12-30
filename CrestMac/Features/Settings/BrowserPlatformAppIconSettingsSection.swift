import SwiftUI

struct BrowserPlatformAppIconSettingsSection: View {
    // MARK: - Static Variables

    /// The size each choice shows its icon at.
    private static let iconSide: CGFloat = 58
    /// An icon's corner, as the icon's own rounding draws it at the size the
    /// choice shows it.
    private static let iconCornerRadius: CGFloat = 13

    // MARK: - Variables

    @AppStorage(BrowserMacAppIconAssets.preferenceKey, store: BrowserMacDockTile.shared.defaults)
    private var selectedName = ""
    /// The custom icon's colors as kept, which the Dock tile plug-in reads.
    @AppStorage(BrowserMacCustomAppIcon.preferenceKey, store: BrowserMacDockTile.shared.defaults)
    private var storedCustomIcon: Data?
    /// Whether every icon follows the system's appearance or keeps to one.
    @AppStorage(BrowserMacAppIconAssets.appearancePreferenceKey, store: BrowserMacDockTile.shared.defaults)
    private var appearanceName = AppearanceMode.system.name
    @State private var appearanceRevision = 0
    /// Whether the system draws every icon, as it does for the Clear and
    /// Tinted icon styles, leaving no colors or appearance to choose.
    @State private var systemDrawsIcons = BrowserMacAppIconAssets.usesSystemAppearance
    @State private var appearanceObserver: BrowserMacAppIconAppearanceObserver?

    var body: some View {
        CrestSettingsGroup(
            "App icon",
            settings: [resettable, appearanceResettable]
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 12)], spacing: 16) {
                iconChoice(name: "", title: "Crest")
                // A house that wears Crest's own icon is the choice above.
                ForEach(SpaceHouse.all.filter { $0.appIconName != nil }, id: \.self) { house in
                    if let icon = house.appIconName {
                        iconChoice(name: icon, title: house.title)
                    }
                }
                iconChoice(name: BrowserMacCustomAppIcon.name, title: "Custom")
            }
            .padding(.vertical, 8)
            if !systemDrawsIcons {
                if selectedName == BrowserMacCustomAppIcon.name {
                    customColors
                }
                appearancePicker
                if !selectedName.isEmpty || appearance.colorScheme != nil {
                    dockRefreshRow
                }
            }
        }
        .onAppear {
            appearanceObserver = BrowserMacAppIconAppearanceObserver {
                BrowserMacAppIconAssets.invalidateSystemAppearanceCache()
                systemDrawsIcons = BrowserMacAppIconAssets.usesSystemAppearance
                appearanceRevision += 1
            }
        }
        .onDisappear {
            appearanceObserver?.stop()
            appearanceObserver = nil
        }
    }

    private var resettable: CrestResettableSetting {
        CrestResettableSetting(title: "App icon", isDefault: selectedName.isEmpty && storedCustomIcon == nil) {
            BrowserMacDockTile.shared.resetIcon()
        }
    }

    private var appearanceResettable: CrestResettableSetting {
        CrestResettableSetting(title: "Appearance", isDefault: appearance == .system) {
            BrowserMacDockTile.shared.keep(.system)
        }
    }

    /// The appearance every icon takes: the system's when none is kept or
    /// the kept name is unknown.
    private var appearance: AppearanceMode {
        AppearanceMode.named(appearanceName) ?? .system
    }

    /// Whether the icons show as on a light or a dark Dock, as the Dock
    /// itself decides.
    private var iconColorScheme: ColorScheme {
        appearance.colorScheme ?? BrowserMacAppIconAssets.systemColorScheme
    }

    /// The custom icon as kept, or Crest's own banners before a person
    /// picked any, or when what is kept can't be read.
    private var customIcon: BrowserMacCustomAppIcon {
        BrowserMacCustomAppIcon.decoded(from: storedCustomIcon) ?? .starting
    }

    /// The custom icon's banners in one well, top to bottom, each its own
    /// color.
    private var customFill: Binding<ColorFill> {
        Binding(
            get: { ColorFill(colors: customIcon.colors, kind: .linear, degrees: 90) },
            set: { wear(BrowserMacCustomAppIcon(colors: $0.colors)) }
        )
    }

    /// The custom icon's colors: a random icon, and the well of its banners,
    /// whose popover shows the icon they make.
    private var customColors: some View {
        // The title and the well share one center line, as the well is taller
        // than a line of text, as a Space's color wells do.
        HStack(spacing: CrestSpacing.small) {
            Text("Colors")
            Spacer(minLength: CrestSpacing.medium)
            Button("Shuffle", systemImage: "shuffle") {
                wear(customIcon.shuffled())
            }
            .labelStyle(.iconOnly)
            .buttonStyle(CrestChromeButtonStyle())
            .help("Shuffle")
            .accessibilityIdentifier("app-icon-custom-shuffle")
            CrestColorWell(title: "Colors", fill: customFill, drawn: nil, preview: iconPreview)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("app-icon-custom-colors")
    }

    /// Whether every icon follows the system's appearance or keeps to its
    /// light or dark artwork.
    private var appearancePicker: some View {
        CrestSettingRow("Appearance", setting: appearanceResettable) {
            Picker(
                "Appearance",
                selection: Binding(get: { appearance }, set: { BrowserMacDockTile.shared.keep($0) })
            ) {
                ForEach(AppearanceMode.all, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("app-icon-appearance")
        }
    }

    private var dockRefreshRow: some View {
        LabeledContent {
            Button("Refresh Dock", action: BrowserMacDockTile.shared.refreshDock)
                .buttonStyle(.crestSecondary)
                .controlSize(.small)
                .fixedSize()
                .accessibilityIdentifier("app-icon-refresh-dock")
        } label: {
            CrestFormFootnote("If the Dock shows the standard icon after Crest quits, refresh the Dock.")
        }
    }

    // MARK: - Actions - Icons

    /// The custom icon in `fill`'s colors, as the Dock would show it, drawn
    /// at the size the popover shows it.
    private func iconPreview(_ fill: ColorFill) -> Image {
        Image(
            nsImage: BrowserMacCustomAppIcon(colors: fill.colors).image(
                for: iconColorScheme, side: CrestColorPopoverMetrics.previewHeight))
    }

    /// The icon `name` names as the Dock shows it: Crest's own for an empty
    /// name, and the custom icon in its colors, or Crest's own banners before
    /// a person picked any, drawn at the size the choice shows it.
    private func icon(named name: String) -> NSImage {
        if name == BrowserMacCustomAppIcon.name, !systemDrawsIcons {
            return customIcon.image(for: iconColorScheme, side: Self.iconSide)
        }
        return BrowserMacAppIconAssets.image(named: name, in: .main, defaults: BrowserMacDockTile.shared.defaults)
            ?? BrowserMacAppIconAssets.defaultIcon(in: .main)
    }

    private func iconChoice(name: String, title: LocalizedStringResource) -> some View {
        CrestSelectableCard(isSelected: selectedName == name, accessibilityLabel: Text(title), density: .compact) {
            select(name)
        } content: {
            VStack(spacing: 6) {
                // The houses' icons are drawn many times the size the choice
                // shows them, which only high-quality scaling keeps smooth.
                Image(nsImage: icon(named: name))
                    .resizable().interpolation(.high).scaledToFit()
                    .id("\(appearanceRevision) \(appearanceName)")
                    .frame(width: Self.iconSide, height: Self.iconSide)
                    .clipShape(.rect(cornerRadius: Self.iconCornerRadius))
                Text(title).font(.caption).foregroundStyle(.primary)
            }
        }
        .accessibilityIdentifier("app-icon-" + (name.isEmpty ? "default" : name))
    }

    // MARK: - Actions - Choosing

    /// Wears the icon `name` names, or says in the window that it couldn't.
    /// The custom icon starts from Crest's own banners when none are kept or
    /// what is kept can't be read.
    private func select(_ name: String) {
        if name == BrowserMacCustomAppIcon.name, BrowserMacCustomAppIcon.decoded(from: storedCustomIcon) == nil {
            BrowserMacCustomAppIcon.starting.store(in: BrowserMacDockTile.shared.defaults)
        }
        report(BrowserMacDockTile.shared.select(name))
    }

    /// Wears the custom icon in `icon`'s colors, or says in the window that
    /// it couldn't.
    private func wear(_ icon: BrowserMacCustomAppIcon) {
        report(BrowserMacDockTile.shared.wear(icon))
    }

    /// Says in the window that the icon couldn't change, unless it did.
    private func report(_ changed: Bool) {
        guard !changed else { return }
        BrowserNoticeCenter.shared.post(.failure(String(localized: "Couldn’t change app icon")))
    }
}
