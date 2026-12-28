import Foundation

enum BrowserShortcutLocalization {
    static func string(
        _ resource: LocalizedStringResource,
        locale: Locale
    ) -> String {
        String(localized: Self.resource(resource, locale: locale))
    }

    static func resource(
        _ resource: LocalizedStringResource,
        locale: Locale
    ) -> LocalizedStringResource {
        var localizedResource = resource
        localizedResource.locale = locale
        return localizedResource
    }

    static func list(
        _ values: [String],
        locale: Locale
    ) -> String {
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: values)
            ?? values.joined(separator: ", ")
    }
}

extension BrowserShortcut {
    var displayString: String {
        displayString()
    }

    func displayString(locale: Locale = .current) -> String {
        (modifiers.displayString + key.displayString(locale: locale)).asPrintedOnKeys
    }

    func spokenDescription(locale: Locale = .current) -> String {
        [
            modifiers.spokenDescription(locale: locale),
            key.spokenDescription(locale: locale),
        ].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var spokenDescription: String {
        spokenDescription()
    }
}

extension BrowserCommand {
    /// The title in `locale`, for text composed around it.
    func title(locale: Locale = .current) -> String {
        BrowserShortcutLocalization.string(self.title, locale: locale)
    }
}

extension BrowserShortcutKey {
    var displayString: String {
        displayString()
    }

    func displayString(locale: Locale = .current) -> String {
        switch self {
        case .character(let character):
            String(character).uppercased()
        case .special(let key):
            key.displayString(locale: locale)
        }
    }

    func spokenDescription(locale: Locale = .current) -> String {
        switch self {
        case .character(let character):
            String(character).lowercased()
        case .special(let key):
            key.spokenDescription(locale: locale)
        }
    }

    var spokenDescription: String {
        spokenDescription()
    }
}

extension ShortcutModifiers {
    var displayString: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }

    func spokenDescription(locale: Locale = .current) -> String {
        let resources: [LocalizedStringResource] = [
            contains(.control) ? "control" : nil,
            contains(.option) ? "option" : nil,
            contains(.shift) ? "shift" : nil,
            contains(.command) ? "command" : nil,
        ].compactMap { $0 }
        return resources.map { resource in
            BrowserShortcutLocalization.string(resource, locale: locale)
        }.joined(separator: " ")
    }

    var spokenDescription: String {
        spokenDescription()
    }
}

extension CommandSection {
    /// The title in `locale`, for text composed around it.
    func title(locale: Locale = .current) -> String {
        BrowserShortcutLocalization.string(self.title, locale: locale)
    }
}

extension ShortcutSpecialKey {
    var displayString: String {
        displayString()
    }

    /// The key's glyph, or its name where no glyph stands for it.
    func displayString(locale: Locale = .current) -> String {
        glyph ?? appleName?.title.map { BrowserShortcutLocalization.string($0, locale: locale) } ?? name
    }

    /// How assistive technology reads the key; a function key is read as its
    /// glyph.
    func spokenDescription(locale: Locale = .current) -> String {
        appleName.map { BrowserShortcutLocalization.string($0.spokenName, locale: locale) } ?? glyph ?? name
    }

    var spokenDescription: String {
        spokenDescription()
    }
}
