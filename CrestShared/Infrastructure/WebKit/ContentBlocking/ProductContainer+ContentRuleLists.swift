import Foundation
import WebKit

extension ProductContainer {
    // MARK: - Static Variables

    /// The store of the content rule lists the app compiles, whose stale ones
    /// it deletes.
    @MainActor static var contentRuleLists: WKContentRuleListStore? {
        #if SLICCY && os(macOS)
            let folder = files.appendingPathComponent("ContentRuleLists", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return WKContentRuleListStore(url: folder)
        #else
            return .default()
        #endif
    }
}
