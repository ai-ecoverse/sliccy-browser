import Foundation

/// Native page confirmation precedes a semantic close. The operation still
/// commits through the store's authority; a deferred result is not a commit.
@MainActor
protocol BrowserPageDismissalAuthorizing: AnyObject {
    // MARK: - Actions - Dismissal

    /// Runs `operation` once the pages being closed or unloaded, including
    /// the window's Peeks over the unloaded tabs, may go.
    func performDismissal(
        of assignments: [BrowserTabRuntimeAssignment],
        unloading: [BrowserTabRuntimeAssignment],
        in browser: BrowserStore,
        completion: @escaping @MainActor (Bool) -> Void,
        operation: @escaping @MainActor () -> Bool
    ) -> Bool
}

extension BrowserStore {
    // MARK: - Actions - Dismissal

    /// Runs `operation` once the pages of `assignments` may go. `unloading`
    /// names tabs that keep their place. Their Peeks are asked, as are saved
    /// and pinned pages unless another window still shows them.
    @discardableResult
    func performPageDismissal(
        of assignments: [BrowserTabRuntimeAssignment],
        unloading: [BrowserTabRuntimeAssignment] = [],
        completion: @escaping @MainActor (Bool) -> Void = { _ in },
        operation: @escaping @MainActor () -> Bool
    ) -> Bool {
        let checked: @MainActor () -> Bool = { [weak self] in
            guard let self,
                (assignments + unloading).allSatisfy({ assignment in
                    self.spaceModel(
                        matching: BrowserSpaceRuntimeAssignment(
                            spaceID: assignment.spaceID, profileID: assignment.profileID)
                    )?.shownTab(assignment.tabID) != nil
                })
            else { return false }
            return operation()
        }
        guard let authorizer = family.pageDismissalAuthorizer else {
            let closed = checked()
            completion(closed)
            return closed
        }
        return authorizer.performDismissal(
            of: assignments, unloading: unloading, in: self, completion: completion, operation: checked)
    }
}
