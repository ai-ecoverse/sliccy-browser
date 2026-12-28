/// The names this app keeps its data under where another app of the same
/// maker may reach the same place.
///
/// Sliccy Browser for Mac shares its keychain access group with the iPad app,
/// which also runs on a Mac, so passwords reach both. What belongs to one app
/// on one device has names of its own there, so neither app reads or deletes
/// the other's. Everywhere else they are the plain names.
enum ProductContainer {
    // MARK: - Actions - Names

    /// What the keychain item `name`, which never leaves this device, is kept
    /// as.
    static func deviceKeychainItem(_ name: String) -> String {
        #if SLICCY && os(macOS)
            "mac.\(name)"
        #else
            name
        #endif
    }
}
