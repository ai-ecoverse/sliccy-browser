import Foundation

extension EraseBrowsingData {
    /// Clears what changed since `since` in the store the profile's pages use,
    /// or in its store on disk, without creating one the profile does not
    /// have. A profile with no store has nothing to clear.
    @MainActor func perform(on binding: WebKitEngineBinding) {
        binding.siteDataCleared?(profileID, nil)
        let store = binding.existingStore(for: profileID, ephemeral: ephemeral)
        Task { [weak binding] in
            let clear: @MainActor () async -> Void = {
                guard let store = await store() else { return }
                await BrowserWebsiteDataStore.clear(categories, since: since, in: store)
            }
            if let binding { await binding.erasing(categories, of: profileID, clear) } else { await clear() }
            binding?.report(DataErased(erasureID: erasureID, erased: true))
        }
    }
}
