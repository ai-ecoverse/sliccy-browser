import Foundation

extension CheckBeforeUnload {
    /// Asks the page's beforeunload handlers whether it may close; a page the
    /// binding no longer holds may go.
    @MainActor func perform(on binding: WebKitEngineBinding) {
        guard let page = binding.page(pageID) else {
            binding.report(BeforeUnloadAnswered(pageID: pageID, proceeds: true))
            return
        }
        page.engine.prepareToClose { [weak binding] proceeds in
            binding?.report(BeforeUnloadAnswered(pageID: pageID, proceeds: proceeds))
        }
    }
}
