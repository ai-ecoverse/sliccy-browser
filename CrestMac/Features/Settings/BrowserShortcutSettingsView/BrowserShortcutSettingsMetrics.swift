import CoreGraphics

enum BrowserShortcutSettingsAccessibilityID {
    static let search = "shortcut-search"
    static let findByKeys = "shortcut-find-by-keys"
    static let filter = "shortcut-filter"
    static let resetAll = "shortcut-reset-all"
    static let question = "shortcut-question"
    static let list = "shortcut-list"
    static let recorderPrefix = "shortcut-"
}

enum BrowserShortcutSettingsMetrics {
    /// Tall enough for a title over a line of small keys, which a row keeps
    /// whether or not it has both. A row of a narrow page grows past it.
    static let rowHeight: CGFloat = 44
    static let symbolWidth: CGFloat = 20
    static let dividerInset = CrestSpacing.medium * 2 + symbolWidth
    /// The button that is a row's keys, wide enough for four modifiers and a
    /// named key, or on a narrow page for most combinations.
    static let keysWidth: CGFloat = 140
    static let narrowKeysWidth: CGFloat = 96
    static let keysHeight: CGFloat = 28
    /// The width of the page under which the keys give some of their room to
    /// the titles, and the buttons stand under the search field.
    static let narrowPageWidth: CGFloat = 400
    /// How much of a row that waits for keys has to show.
    static let recordingVisibility = 0.2
    static let promptScale: CGFloat = 0.75
    static let resetDiameter: CGFloat = 18
    static let resetOutset: CGFloat = 5
    static let resetTarget = resetDiameter + resetOutset * 2
    static let findByKeysSize = CGSize(width: 124, height: CrestFieldMetrics.pointerSearchHeight)
}
