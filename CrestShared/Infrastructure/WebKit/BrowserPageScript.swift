import Foundation

/// A script Crest runs in web pages, kept as a JavaScript file the app
/// bundles. A script every engine and platform runs is a `ContentBridge` of the
/// core's instead.
struct BrowserPageScript {
    // MARK: - Types

    /// A class of the app or framework whose bundle holds the scripts.
    private final class BundleMarker {}

    // MARK: - Static Variables

    /// How a page's intentional player is told from decoration. Picture in
    /// Picture adds its own presentation and viewport requirements; Now Playing
    /// also keeps paused and background playback while the player still exists.
    static let mediaPlayerPolicy = Self("media-player-policy")

    // MARK: - Variables

    let source: String

    // MARK: - Initializers

    /// Reads the bundled `name`.js, with what each of its placeholders stands
    /// for in `values`. The file ends in a newline the script does not have.
    init(_ name: String, values: [String: String] = [:]) {
        guard let url = Bundle(for: BundleMarker.self).url(forResource: name, withExtension: "js"),
            let file = try? String(contentsOf: url, encoding: .utf8)
        else {
            assertionFailure("The app bundles no page script named \(name).js.")
            DiagnosticLog.pages.error("The app bundles no page script named \(name).js.")
            source = ""
            return
        }
        source = values.reduce(file.hasSuffix("\n") ? String(file.dropLast()) : file) { script, value in
            assert(script.contains(value.key), "\(name).js has no placeholder \(value.key).")
            return script.replacingOccurrences(of: value.key, with: value.value)
        }
    }
}
