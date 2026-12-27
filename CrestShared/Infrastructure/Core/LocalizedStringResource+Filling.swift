import Foundation

extension LocalizedStringResource {
    // MARK: - Actions - Filling

    /// One of the core's templates in the person's language, with `arguments`
    /// in place of each `%@` it spells.
    func filled(with arguments: String...) -> String {
        filled(with: arguments)
    }

    func filled(with arguments: [String]) -> String {
        String(format: String(localized: self), locale: .current, arguments: arguments)
    }
}
