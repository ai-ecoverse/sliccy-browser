import AppKit
import SwiftUI

/// Shared by Crest and its Dock tile plug-in. Palette choices never write system appearance preferences.
enum BrowserMacAppIconAssets {
    static let preferenceKey = "crest.appearance.appIcon"
    /// Whether every icon follows the system's appearance or keeps to its
    /// light or dark artwork, kept beside the icon choice.
    static let appearancePreferenceKey = "crest.appearance.appIconAppearance"
    static let preferenceDomainKey = "CrestAppIconPreferenceDomain"
    static let changedNotification = Notification.Name("com.pauldavis.crest.appIconChanged")
    static let systemAppearanceKey = "AppleIconAppearanceTheme"
    /// The name of Crest's own icon's exports, `CrestDockLight` and
    /// `CrestDockDark`.
    private static let ownIconName = "Crest"
    /// The schemes an icon can be kept to, by the names the app keeps, which
    /// are the core's `AppearanceMode` names. Any other name follows the
    /// system. They stand here because the plug-in doesn't link the core.
    private static let keptSchemes: [String: ColorScheme] = ["light": .light, "dark": .dark]

    static var usesSystemAppearance: Bool {
        let theme = UserDefaults.standard.string(forKey: systemAppearanceKey)?.lowercased() ?? ""
        return theme.contains("clear") || theme.contains("tinted") || theme.contains("mono")
    }

    /// The palette images already loaded, by bundle and resource. Settings
    /// asks for every one on each layout pass of its icon grid.
    @MainActor private static var loadedImages: [String: NSImage] = [:]
    @MainActor private static var cachedDefaultIcons: [String: NSImage] = [:]

    @MainActor
    static func defaultIcon(in bundle: Bundle) -> NSImage {
        let key = bundle.bundlePath
        if let cached = cachedDefaultIcons[key] { return cached }
        let image = NSWorkspace.shared.icon(forFile: key)
        cachedDefaultIcons[key] = image
        return image
    }

    @MainActor
    static func invalidateSystemAppearanceCache() {
        cachedDefaultIcons.removeAll(keepingCapacity: true)
    }

    /// The icon `name` names, in the appearance kept in `defaults`, the icon
    /// choice's own: following the system's, or kept light or dark. The
    /// custom icon is drawn from the colors kept there too; the houses'
    /// icons, and Crest's own when it keeps to one appearance, are their
    /// finished exports. Nil when Icon Services should draw Crest's own icon.
    @MainActor
    static func image(named name: String, in bundle: Bundle, defaults: UserDefaults) -> NSImage? {
        let keptScheme = defaults.string(forKey: appearancePreferenceKey).flatMap { keptSchemes[$0] }
        if name.isEmpty, keptScheme == nil { return nil }
        let resource = name.isEmpty ? ownIconName : name
        guard isValidPaletteIconName(resource) else { return nil }
        let custom = name == BrowserMacCustomAppIcon.name ? BrowserMacCustomAppIcon.stored(in: defaults) : nil
        guard custom != nil || loadedImage(resource + "DockLight", in: bundle) != nil else { return nil }
        let theme = UserDefaults.standard.string(forKey: systemAppearanceKey)?.lowercased() ?? ""
        // All palette variants deliberately share their monochrome layers. Let Icon
        // Services render Clear and Tinted, including the system's glass treatment.
        if theme.contains("clear") || theme.contains("tinted") || theme.contains("mono") {
            return defaultIcon(in: bundle)
        }
        let colorScheme = keptScheme ?? systemColorScheme
        if let custom { return custom.image(for: colorScheme) }
        // Both exports contain the same macOS margin and explicit 1x/2x images.
        // Use the finished artwork directly in the Dock and settings selector.
        return loadedImage(resource + (colorScheme == .dark ? "DockDark" : "DockLight"), in: bundle)
    }

    /// Whether an icon that follows the system shows as on a light or a dark
    /// Dock: as the system's icon theme is, or as the application's
    /// appearance is when the theme names neither.
    @MainActor
    static var systemColorScheme: ColorScheme {
        let theme = UserDefaults.standard.string(forKey: systemAppearanceKey)?.lowercased() ?? ""
        let systemIsDark =
            theme.contains("dark")
            || (!theme.contains("light")
                && NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        return systemIsDark ? .dark : .light
    }

    private static func isValidPaletteIconName(_ name: String) -> Bool {
        guard name != ownIconName else { return true }
        guard name.hasPrefix("Crest") else { return false }
        let suffix = name.dropFirst(5)
        guard let first = suffix.first, first.isASCII, first.isUppercase else { return false }
        let tail = suffix.dropFirst()
        guard (1...20).contains(tail.count) else { return false }
        return tail.allSatisfy { $0.isASCII && $0.isLowercase }
    }

    @MainActor
    private static func loadedImage(_ resource: String, in bundle: Bundle) -> NSImage? {
        let key = bundle.bundlePath + "/" + resource
        if let image = loadedImages[key] { return image }
        let image = bundle.image(forResource: NSImage.Name(resource))
        loadedImages[key] = image
        return image
    }
}

/// UserDefaults observes the icon preference across processes; the theme notification
/// also covers automatic light/dark transitions. Each owner explicitly stops observing.
@MainActor
final class BrowserMacAppIconAppearanceObserver: NSObject {
    private let changed: () -> Void
    private var isObserving = true

    init(changed: @escaping () -> Void) {
        self.changed = changed
        super.init()
        UserDefaults.standard.addObserver(
            self, forKeyPath: BrowserMacAppIconAssets.systemAppearanceKey,
            options: [], context: nil)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(themeChanged),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    func stop() {
        guard isObserving else { return }
        isObserving = false
        UserDefaults.standard.removeObserver(self, forKeyPath: BrowserMacAppIconAssets.systemAppearanceKey)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    override nonisolated func observeValue(
        forKeyPath keyPath: String?, of object: Any?,
        change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?
    ) {
        Task { @MainActor [weak self] in self?.changed() }
    }

    @objc nonisolated private func themeChanged() {
        Task { @MainActor [weak self] in self?.changed() }
    }
}
