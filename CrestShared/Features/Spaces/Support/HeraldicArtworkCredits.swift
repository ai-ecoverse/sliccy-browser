import Foundation

/// Who drew the crest artwork, as the bundled credits file lists them.
enum HeraldicArtworkCredits {
    static let text: String = {
        guard let url = Bundle.main.url(forResource: "HeraldicArtworkCredits", withExtension: "txt"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return "Game-icons.net · CC BY 3.0" }
        return text
    }()
}
