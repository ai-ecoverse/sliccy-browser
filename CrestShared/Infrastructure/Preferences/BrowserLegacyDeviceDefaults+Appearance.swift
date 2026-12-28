import Foundation

/// How Crest looked on this device as an older release kept it in defaults,
/// one key a choice, before the core did.
extension BrowserLegacyDeviceDefaults {
    // MARK: - Types

    enum AppearanceKey: String {
        case tabs = "crest.appearance.tabs"
        case address = "crest.appearance.address"
        case cornerRadius = "crest.appearance.cornerRadius"
        case mode = "crest.appearance.mode"
        case surfaceMaterial = "crest.appearance.surfaceMaterial"
        case surfaceTone = "crest.appearance.surfaceTone"
        case darkSpaceDimming = "crest.appearance.darkSpaceDimming"
        case spaceIcons = "crest.appearance.space-icons"
        case spaceIconSizing = "crest.appearance.spaceIconSizing"
        case spaceIconScale = "crest.appearance.spaceIconScale"
        case tabScale = "crest.appearance.tabScale"
        case sidebarSpacing = "crest.appearance.sidebar-spacing"
        case pinColumns = "crest.appearance.pinColumns"
        case pinsFillRow = "crest.appearance.pinsFillRow"
        case peekSize = "crest.appearance.peek-size"
        case peekOpenLength = "crest.appearance.peek-open-length"
        case previewsTabsOnHover = "crest.appearance.hover-preview.tabs"
        case previewsFoldersOnHover = "crest.appearance.hover-preview.folders"
        case animatesSpacePages = "crest.appearance.animate-space-pages"
        case windowBorderWidth = "crest.appearance.window-border-width"
        case borderless = "crest.appearance.borderless"
        /// Where a phone or tablet kept the choice before `borderless`.
        case mobileBorderless = "crest.sidebar.collapsed.fullscreen.mobile"
        case pictureInPictureBorder = "crest.appearance.pictureInPictureBorder"
        case pictureInPictureSquareCorners = "crest.appearance.pictureInPictureSquareCorners"
        case sidebarOnRight = "crest.appearance.sidebar-on-right"
        case addressBarPlacement = "crest.appearance.address-bar-placement"
        case sidebarRevealWidth = "crest.appearance.sidebar-reveal-width"
        case sidebarRevealDelay = "crest.appearance.sidebar-reveal-delay"
        case sidebarSlideLength = "crest.appearance.sidebar-slide-length"
        /// Where Sidebar slide time was kept while every appearance save also
        /// wrote its 240 ms default, so a stored 240 there says nothing about
        /// what the person chose.
        case sidebarSlideDuration = "crest.appearance.sidebar-slide-duration"
        case revealsSidebarInFullScreen = "crest.appearance.sidebar-fullscreen-reveal"
        case revealsSidebarOnSpaceShortcut = "crest.appearance.sidebar-space-shortcut-reveal"
        case allowsFloatingSidebar = "crest.sidebar.allows-floating"
        case foldersAlwaysVisible = "crest.folders.alwaysShowHighlights"
        case foldersShowTabCounts = "crest.folders.showsTabCounts"
        case foldersShowBorders = "crest.folders.showsBorders"
        case foldersIconOnly = "crest.folders.iconOnly"
        case foldersTintTitle = "crest.folders.tintsTitle"
        case groupsAlwaysVisible = "crest.groups.alwaysShowHighlights"
        case groupsShowTabCounts = "crest.groups.showsTabCounts"
        case groupsShowBorders = "crest.groups.showsBorders"
        case groupsTintTitle = "crest.groups.tintsTitle"
        case libraryLayout = "crest.library.layout"
    }

    // MARK: - Static Variables

    private static let sidebarSlideDurationDefault: Double = 240
    /// The corner radius the tab choices held as fully round.
    private static let roundCornerRadius: Double = 24
    /// The sizes the presets before the slider stored, which sit between its
    /// steps, and the steps that now carry their names.
    private static let presetTabSizes: [(stored: Double, step: Double)] = [(0.85, 0.8), (1.15, 1.2)]
    private static let presetTolerance = 0.005

    // MARK: - Actions - Reading

    /// The look `environment`'s defaults hold, or nil where they hold only
    /// the standard one. Its numbers are as stored: the core holds each to
    /// its range. The keys stay in place, so an older build still finds them.
    static func appearance(
        for environment: BrowserLaunchEnvironment, standard: UserDefaults = .standard
    ) -> DeviceAppearance.Seed? {
        guard let defaults = Self.defaults(for: environment, standard: standard) else { return nil }
        let look = appearance(in: defaults)
        return look == DeviceAppearance.default.seed ? nil : look
    }

    /// The Library layout an older release kept, which joins the core even
    /// where the core already keeps the look, and is then forgotten.
    static func takeLibraryLayout(
        for environment: BrowserLaunchEnvironment, standard: UserDefaults = .standard
    ) -> LibraryLayout? {
        guard !ProductContainer.isShared else { return nil }
        guard let defaults = Self.defaults(for: environment, standard: standard) else { return nil }
        let layout = LibraryLayout.named(defaults.string(forKey: AppearanceKey.libraryLayout.rawValue))
        defaults.removeObject(forKey: AppearanceKey.libraryLayout.rawValue)
        return layout
    }

    private static func appearance(in defaults: UserDefaults) -> DeviceAppearance.Seed {
        var look = DeviceAppearance.default.seed
        readTabs(in: defaults, into: &look)
        readAddress(in: defaults, into: &look.address)
        readSidebar(in: defaults, into: &look)
        readWindow(in: defaults, into: &look)
        defaults.read(.mode, as: AppearanceMode.named, into: &look.mode)
        defaults.read(.surfaceMaterial, as: SurfaceMaterial.named, into: &look.surfaceMaterial)
        defaults.read(.surfaceTone, as: SurfaceTone.named, into: &look.surfaceTone)
        defaults.read(.darkSpaceDimming, into: &look.darkSpaceDimming)
        defaults.read(.peekSize, into: &look.peekSize)
        defaults.read(.peekOpenLength, into: &look.peekOpenLength)
        defaults.read(.animatesSpacePages, into: &look.animatesSpacePages)
        return look
    }

    private static func readTabs(in defaults: UserDefaults, into look: inout DeviceAppearance.Seed) {
        let stored = defaults.data(forKey: AppearanceKey.tabs.rawValue)
        if let stored, let tabs = try? JSONDecoder().decode(LegacyLook.self, from: stored) {
            tabs.read(.borders, into: &look.tabs.borders)
            tabs.read(.outlinesSelectedTabs, into: &look.tabs.outlinesSelectedTabs)
            tabs.read(.selectedTabStyle, into: &look.tabs.selectedTabStyle)
            tabs.read(.selectedTabOpacity, into: &look.tabs.selectedTabOpacity)
            tabs.read(.tintsSelectedPins, into: &look.tabs.tintsSelectedPins)
            tabs.read(.usesWebsitePinColor, into: &look.tabs.usesWebsitePinColor)
            tabs.read(.dimsUnloadedTabs, into: &look.tabs.dimsUnloadedTabs)
            tabs.read(.pinFill, into: &look.tabs.pinFill)
            tabs.read(.pinGlow, into: &look.tabs.pinGlow)
            tabs.read(.hoverFill, into: &look.tabs.hoverFill)
            tabs.read(.color, into: &look.tabs.color)
            tabs.read(.statusStyle, into: &look.tabs.statusStyle)
            tabs.read(.showsAudioVisualizer, into: &look.tabs.showsAudioVisualizer)
            // The corner radius was one of the tab choices before it had a
            // key of its own.
            tabs.read(.cornerRadius, into: &look.cornerRadius)
            if look.cornerRadius == roundCornerRadius { look.cornerRadius = AppearanceNumber.cornerRadius.maximum }
        }
        if defaults.object(forKey: AppearanceKey.cornerRadius.rawValue) != nil {
            look.cornerRadius = defaults.double(forKey: AppearanceKey.cornerRadius.rawValue)
        }
    }

    private static func readAddress(in defaults: UserDefaults, into look: inout AddressAppearance) {
        guard let stored = defaults.data(forKey: AppearanceKey.address.rawValue),
            let address = try? JSONDecoder().decode(LegacyLook.self, from: stored)
        else { return }
        address.read(.fill, into: &look.fill)
        address.read(.border, into: &look.border)
        address.read(.usesAccentWhenEditing, into: &look.usesAccentWhenEditing)
        address.read(.animatesIntoCommandPalette, into: &look.animatesIntoCommandPalette)
        address.read(.tintsPaletteWithSpaceAccent, into: &look.tintsPaletteWithSpaceAccent)
        address.read(.showsCopyURLButton, into: &look.showsCopyURLButton)
        address.read(.opensNewTabAtField, into: &look.opensNewTabAtField)
        address.read(.display, into: &look.display)
        address.read(.color, into: &look.color)
    }

    private static func readSidebar(in defaults: UserDefaults, into look: inout DeviceAppearance.Seed) {
        look.spaceIcons = SpaceIconDisplay.named(defaults.string(forKey: AppearanceKey.spaceIcons.rawValue))
        defaults.read(.spaceIconSizing, as: SpaceIconSizing.named, into: &look.spaceIconSizing)
        defaults.read(.spaceIconScale, into: &look.spaceIconScale)
        defaults.read(.tabScale, into: &look.tabSize)
        if let preset = presetTabSizes.first(where: { abs($0.stored - look.tabSize) < presetTolerance }) {
            look.tabSize = preset.step
        }
        defaults.read(.sidebarSpacing, as: SidebarSpacing.named, into: &look.sidebarSpacing)
        if let columns = defaults.object(forKey: AppearanceKey.pinColumns.rawValue) as? Int {
            look.pinLayout = PinLayout.all.first { $0.preferredColumns == columns } ?? .balanced
        }
        defaults.read(.pinsFillRow, into: &look.pinsFillRow)
        defaults.read(.previewsTabsOnHover, into: &look.previewsTabsOnHover)
        defaults.read(.previewsFoldersOnHover, into: &look.previewsFoldersOnHover)
        defaults.read(.foldersAlwaysVisible, into: &look.folders.alwaysVisible)
        defaults.read(.foldersShowTabCounts, into: &look.folders.showsTabCounts)
        defaults.read(.foldersShowBorders, into: &look.folders.showsBorders)
        defaults.read(.foldersIconOnly, into: &look.folders.iconOnly)
        defaults.read(.foldersTintTitle, into: &look.folders.tintsTitle)
        defaults.read(.groupsAlwaysVisible, into: &look.groups.alwaysVisible)
        defaults.read(.groupsShowTabCounts, into: &look.groups.showsTabCounts)
        defaults.read(.groupsShowBorders, into: &look.groups.showsBorders)
        defaults.read(.groupsTintTitle, into: &look.groups.tintsTitle)
    }

    private static func readWindow(in defaults: UserDefaults, into look: inout DeviceAppearance.Seed) {
        var borderless = defaults.bool(forKey: AppearanceKey.mobileBorderless.rawValue)
        defaults.read(.borderless, into: &borderless)
        if borderless { look.windowBorderWidth = 0 }
        defaults.read(.windowBorderWidth, into: &look.windowBorderWidth)
        defaults.read(.pictureInPictureBorder, into: &look.showsPictureInPictureBorder)
        defaults.read(.pictureInPictureSquareCorners, into: &look.usesSquarePictureInPictureCorners)
        defaults.read(.sidebarOnRight, into: &look.sidebarOnRight)
        defaults.read(.addressBarPlacement, as: AddressBarPlacement.named, into: &look.addressBarPlacement)
        defaults.read(.sidebarRevealWidth, into: &look.sidebarRevealWidth)
        defaults.read(.sidebarRevealDelay, into: &look.sidebarRevealDelay)
        var slide = sidebarSlideDurationDefault
        defaults.read(.sidebarSlideDuration, into: &slide)
        if slide != sidebarSlideDurationDefault { look.sidebarSlideLength = slide }
        defaults.read(.sidebarSlideLength, into: &look.sidebarSlideLength)
        defaults.read(.revealsSidebarInFullScreen, into: &look.revealsSidebarInFullScreen)
        defaults.read(.revealsSidebarOnSpaceShortcut, into: &look.revealsSidebarOnSpaceShortcut)
        defaults.read(.allowsFloatingSidebar, into: &look.allowsFloatingSidebar)
    }
}

extension UserDefaults {
    /// Puts what `key` holds into `choice`, which stays as it is where the
    /// key holds nothing of its kind.
    fileprivate func read<Value>(_ key: BrowserLegacyDeviceDefaults.AppearanceKey, into choice: inout Value) {
        if let value = object(forKey: key.rawValue) as? Value { choice = value }
    }

    fileprivate func read<Value>(
        _ key: BrowserLegacyDeviceDefaults.AppearanceKey, as named: (String?) -> Value?, into choice: inout Value
    ) {
        if let value = named(string(forKey: key.rawValue)) { choice = value }
    }
}

/// The tab or address choices an older release encoded together. A choice it
/// saved before the choice existed, or that this build does not know, stays
/// at its standard and spoils none of the others.
private struct LegacyLook: Decodable {
    enum CodingKeys: String, CodingKey {
        case borders, outlinesSelectedTabs, selectedTabStyle, selectedTabOpacity, tintsSelectedPins
        case usesWebsitePinColor, dimsUnloadedTabs, pinFill, pinGlow, hoverFill, color, statusStyle
        case showsAudioVisualizer, cornerRadius
        case fill, border, usesAccentWhenEditing, animatesIntoCommandPalette, tintsPaletteWithSpaceAccent
        case showsCopyURLButton, opensNewTabAtField, display
    }

    private let choices: KeyedDecodingContainer<CodingKeys>

    init(from decoder: any Decoder) throws {
        choices = try decoder.container(keyedBy: CodingKeys.self)
    }

    func read<Value: Decodable>(_ key: CodingKeys, into choice: inout Value) {
        if let value = try? choices.decode(Value.self, forKey: key) { choice = value }
    }
}
