#if SLICCY && os(macOS)
    import Foundation

    extension BrowserStore {
        /// Has a new install open on the tab it was on, which may be the one
        /// SLICC runs in, rather than on the Start Page. The core imports
        /// preferences once, so a session that has some keeps its own.
        func startOnLastTabWhenNew(in launch: BrowserLaunchEnvironment) {
            guard workspaceModel?.appPreferences == nil else { return }
            var first = LegacyAppPreferences.read(for: launch)
            first.startupBehavior = StartupBehavior.lastActiveTab.name
            sendAppPreferences(ImportAppPreferences(workspaceID: family.workspaceID, legacy: first))
        }
    }
#endif
