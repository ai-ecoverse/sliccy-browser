import Foundation

/// Every identity the apps fix rather than make: each one is kept from one
/// launch to the next, so its value never changes. Each is named here once,
/// and no other file writes out an identity.
enum BrowserFixedIDs {
    // MARK: - Static Variables

    /// The first normal browser window, the same in every launch, so the
    /// window a launch opens finds the layout and place its last launch left
    /// it.
    static let initialWindow = UUID(
        uuid: (
            0x3A, 0x92, 0xC7, 0xE8, 0x46, 0xF1, 0x4D, 0x55,
            0x86, 0xBB, 0x0F, 0x22, 0x67, 0x47, 0xF8, 0xD1
        ))

    /// The namespace every named isolated launch makes its own website data
    /// stores from. Another value would leave every isolated launch's
    /// existing stores behind.
    static let isolatedWebsiteDataStores = UUID(
        uuid: (
            0x04, 0xD9, 0xF6, 0x02, 0x91, 0x35, 0x49, 0x33,
            0x88, 0xBF, 0xBD, 0xB6, 0x2C, 0x7D, 0x61, 0x9D
        ))

    /// The namespace Sliccy Browser for Mac makes its profiles' website data
    /// stores from. Another value would leave every one of them behind.
    static let sliccyMacWebsiteDataStores = UUID(
        uuid: (
            0x68, 0x09, 0x75, 0xB9, 0x42, 0xAE, 0x46, 0x69,
            0xAC, 0x25, 0x49, 0x76, 0x4A, 0xC5, 0xAD, 0xCA
        ))
}
