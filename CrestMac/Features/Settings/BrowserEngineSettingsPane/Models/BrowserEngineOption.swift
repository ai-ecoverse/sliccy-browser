import SwiftUI

/// Describes a selectable engine with its own artwork and capabilities.
struct BrowserEngineOption: Identifiable {
    // MARK: - Static Variables

    static let all: [BrowserEngineOption] = [
        BrowserEngineOption(
            engine: .chromium, logo: "EngineChromium",
            benefits: [
                "Smooth webpage performance",
                "Chrome Web Store extensions",
                "Protected video, with WebKit fallback",
            ]),
        BrowserEngineOption(
            engine: .webKit, logo: "EngineWebKit",
            benefits: [
                "Native macOS handling",
                "FairPlay protected video",
                "Reader Mode",
            ]),
    ]

    // MARK: - Variables

    let engine: EngineKind
    let logo: String
    let benefits: [LocalizedStringResource]
    var id: EngineKind { engine }

    // MARK: - Actions - Lookup

    /// The name of `engine`'s logo in the app's assets, or nil for an engine
    /// this list does not show.
    static func logo(of engine: EngineKind) -> String? {
        all.first { $0.engine == engine }?.logo
    }
}
