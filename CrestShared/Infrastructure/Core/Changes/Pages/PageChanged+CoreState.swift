import Foundation

// MARK: - Types

/// A page shows another document, or the one it shows took another title.
struct PageDocumentChanged: FollowedEvent {
    let pageID: UUID
    /// Another document took the page.
    let isNew: Bool
}

extension PageChanged {
    /// A page that stays open keeps its object, which notifies only for what
    /// really changed. The core publishes a page's `PageOpened` before any
    /// change to it, so a change for a page the state does not hold is about
    /// one already removed and changes nothing.
    @MainActor func apply(to state: CoreState) {
        state.pages[self.page.id]?.update(self.page)
    }

    @MainActor func apply(to core: CrestCore, in batch: inout CoreChangeBatch) {
        // Read before the change lands: whether it moves the page to another
        // engine, and whether it brings another document or title.
        if let before = core.state.pages[page.id] {
            if before.engine != page.engine { batch.movedPages.append(page.id) }
            let isNew = before.mediaDocument != page.mediaDocument
            if isNew || before.live.title != page.live.title {
                batch.note(PageDocumentChanged(pageID: page.id, isNew: isNew), as: PageDocumentChanged.self)
            }
        }
        apply(to: core.state)
    }
}
