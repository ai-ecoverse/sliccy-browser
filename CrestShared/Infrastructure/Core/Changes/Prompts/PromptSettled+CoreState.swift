import Foundation

extension PromptSettled: CorePromptChange {
    @MainActor func apply(to state: CoreState) {}

    @MainActor func present(on host: any CorePromptHost) {
        host.dismiss(self)
    }
}
