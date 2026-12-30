import Foundation

extension EraseProfileData {
    /// Erases every store WebKit keeps for the profile. One that keeps
    /// nothing on disk goes with its store in memory, which no page it builds
    /// uses again, and so does a page built ahead in it, which would hold its
    /// store.
    @MainActor func perform(on binding: WebKitEngineBinding) {
        binding.dropReadyPage(forProfile: profileID)
        binding.memoryStores[profileID] = nil
        guard !ephemeral else {
            binding.report(DataErased(erasureID: erasureID, erased: true))
            return
        }
        binding.sessionCookies?.forget(profile: profileID)
        let stores = binding.profileStores
        Task { [weak binding] in
            let erased: Bool
            do {
                try await stores.removeProfile(profileID, ephemeral: ephemeral)
                erased = true
            } catch {
                erased = false
            }
            binding?.report(DataErased(erasureID: erasureID, erased: erased))
        }
    }
}
