import Foundation

enum BrowserUtilityPresentation {
    static func historyVisits(
        host: String,
        count: Int
    ) -> LocalizedStringResource {
        "\(host) · \(max(count, 0)) visits"
    }
}
