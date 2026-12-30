#if SLICCY
    import Foundation

    /// An app on a Mac that Send to Mac offers, as its menu names it.
    ///
    /// Sliccy and Sliccy Browser on one Mac are two devices, which only their
    /// Mac's name links. That name then means Sliccy Browser, which opens any
    /// web tab, and Sliccy, which opens one only in a running SLICC, comes
    /// below it as "SLICC on" that Mac. Sliccy alone on a Mac has the Mac's
    /// name. Nothing is merged, so two Macs of one name both stay in the menu.
    struct SliccyTabReceiver: Identifiable, Equatable, Sendable {
        // MARK: - Variables

        /// The device the tab goes to.
        let id: String
        let label: String

        // MARK: - Actions - Listing

        /// The Mac apps among `devices`, in their order. `thisMac` names the
        /// Mac this app is Sliccy Browser on, which isn't among them.
        static func all(among devices: [SliccySharedDevice], thisMac: String? = nil) -> [SliccyTabReceiver] {
            let browsers = devices.filter(\.isMacBrowser)
            let launchers = devices.filter(\.isMac)
            var names: [String] = []
            for name in [thisMac].compactMap(\.self) + browsers.map(\.name) where !names.contains(name) {
                names.append(name)
            }
            let beside = names.flatMap { name in
                browsers.filter { $0.name == name }.map { SliccyTabReceiver(id: $0.id, label: name) }
                    + launchers.filter { $0.name == name }.map {
                        SliccyTabReceiver(id: $0.id, label: String(localized: "SLICC on \(name)"))
                    }
            }
            let alone = launchers.filter { !names.contains($0.name) }.map {
                SliccyTabReceiver(id: $0.id, label: $0.name)
            }
            return beside + alone
        }
    }
#endif
