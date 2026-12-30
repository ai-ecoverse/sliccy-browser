import Foundation

/// Whether a way into the DevTools protocol opens as Crest launches: the port,
/// or on the Mac the link to Sliccy. Each does until the person turns it off,
/// and Crest remembers each time they turn it off or on.
struct DevToolsLaunchChoice {
    // MARK: - Static Variables

    /// What the port's choice is kept as.
    static let portKey = ProductContainer.setting("devTools.isOn")
    /// What the Sliccy link's choice is kept as.
    static let launcherLinkKey = "devTools.launcherLink"

    // MARK: - Variables

    private let key: String
    private let defaults: UserDefaults

    /// Whether it opens at launch: it does unless the person last turned it
    /// off.
    var opensAtLaunch: Bool { defaults.object(forKey: key) as? Bool ?? true }

    // MARK: - Initializers

    init(key: String = Self.portKey, defaults: UserDefaults = .standard) {
        self.key = key
        self.defaults = defaults
    }

    // MARK: - Mutators

    /// Remembers that the person turned it on or off.
    func remember(_ isOn: Bool) {
        defaults.set(isOn, forKey: key)
    }
}
