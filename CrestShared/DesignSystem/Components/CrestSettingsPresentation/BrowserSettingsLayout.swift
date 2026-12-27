import CoreGraphics

/// The measurements the Settings window and its pages lay out with.
enum BrowserSettingsLayout {
    static let sidebarWidth = CGFloat(DesignLayout.settingsSidebarWidth.points)
    static let sidebarIconSize: CGFloat = 24
    /// The narrowest a page beside the sidebar is laid out.
    static let minimumPageWidth: CGFloat = 320
    /// The narrowest Settings is laid out, the sidebar and a page with the
    /// line between them. In less room it scrolls sideways.
    static let minimumWidth = sidebarWidth + 1 + minimumPageWidth
    static let maximumReadableContentWidth: CGFloat = 700
    /// The width of a settings page's one column of grouped rows.
    static let formColumnWidth = CGFloat(DesignLayout.settingsFormWidth.points)
    /// The least space kept between the column and the page's edges.
    static let formMinimumInset = CGFloat(DesignLayout.settingsFormInset.points)

    /// The margin that centres the settings column in a page of the given
    /// width, and keeps at least the minimum on each side of a narrow one.
    static func formInset(for width: CGFloat, columnWidth: CGFloat = formColumnWidth) -> CGFloat {
        max(formMinimumInset, (width - columnWidth) / 2)
    }
}
