import Foundation

/// What a command needs the engine of a page to do. Without it the command
/// never runs on that page, however the page changes, where a command its
/// page can't run yet may run in a moment.
@MainActor
struct BrowserMacEngineNeed {
    // MARK: - Variables

    /// Whether the command's page has what it needs now, a loaded document
    /// included where it acts on one.
    let isMet: (BrowserCommandActions) -> Bool
    /// Whether the engine of the command's page, or the one new pages open
    /// on while there is none, does what the command needs.
    let isInEngine: (BrowserCommandActions) -> Bool

    // MARK: - Initializers

    /// `capability` for the document the page commands act on.
    static func commandPage(_ capability: EngineCapability) -> BrowserMacEngineNeed {
        BrowserMacEngineNeed(
            isMet: { $0.commandPageSupports(capability) },
            isInEngine: {
                $0.commandPage?.pageEngine.registration.supports(capability) ?? $0.supportsEngineCapability(capability)
            })
    }

    /// `capability` for the document the window shows.
    static func shownPage(_ capability: EngineCapability) -> BrowserMacEngineNeed {
        BrowserMacEngineNeed(
            isMet: { $0.supportsPageCapability(capability) }, isInEngine: { $0.supportsEngineCapability(capability) })
    }

    /// `capability` for the window, whether or not it shows a document yet.
    static func window(_ capability: EngineCapability) -> BrowserMacEngineNeed {
        BrowserMacEngineNeed(
            isMet: { $0.supportsEngineCapability(capability) }, isInEngine: { $0.supportsEngineCapability(capability) })
    }
}
