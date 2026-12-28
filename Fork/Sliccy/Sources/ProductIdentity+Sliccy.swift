#if SLICCY
    import Foundation

    /// Sliccy Browser's name where the app names itself, in About, print jobs
    /// and sign-in prompts, in a build made with `Fork/Sliccy/Sliccy.xcconfig`.
    /// On iPhone, iPad and Apple Vision Pro, everything that finds the app's
    /// data keeps Crest's names, so the folders and logs stay where the first
    /// releases put them. The Mac app has folders of its own, so it never opens
    /// the data of a Crest beside it, nor that of the iPad app, which keeps its
    /// own under Crest's name in the same container.
    enum ProductIdentity {
        static let name = "Sliccy Browser"
        /// Names the keychain entries on every platform, the passwords iCloud
        /// Keychain carries between them included, so it never changes. The
        /// apps' access group keeps them apart from Crest's.
        static let serviceNamespace = "com.pauldavis.crest"
        #if os(macOS)
            static let bundleIdentifier = "ai.sliccy.browser"
            /// A copy built under another identifier, as for a test, keeps a
            /// folder of that name.
            static let storageDirectoryName =
                Bundle.main.bundleIdentifier.flatMap { $0 == bundleIdentifier ? nil : $0 } ?? name
        #else
            static let bundleIdentifier = "com.pauldavis.crest"
            static let storageDirectoryName = "Crest"
        #endif
    }
#endif
