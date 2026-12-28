#if SLICCY
    /// Sliccy Browser's name where the app names itself, in About, print jobs
    /// and sign-in prompts, in a build made with `Fork/Sliccy/Sliccy.xcconfig`.
    /// On iPhone, iPad and Apple Vision Pro, everything that finds the app's
    /// data keeps Crest's names, so the folders, keychain entries and logs stay
    /// where the first releases put them. The Mac app has its own, so it never
    /// opens the data of a Crest installed beside it.
    enum ProductIdentity {
        static let name = "Sliccy Browser"
        #if os(macOS)
            static let bundleIdentifier = "ai.sliccy.browser"
            static let storageDirectoryName = name
        #else
            static let bundleIdentifier = "com.pauldavis.crest"
            static let storageDirectoryName = "Crest"
        #endif
        static let serviceNamespace = bundleIdentifier
    }
#endif
