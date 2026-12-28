import CoreGraphics

extension SidebarSpacing {
    // MARK: - Actions - Room

    /// The room this choice keeps where the sidebar is designed with
    /// `designed`, and never less than `minimum`.
    func gap(_ designed: CGFloat, minimum: CGFloat = 0) -> CGFloat {
        max(minimum, designed * CGFloat(factor))
    }
}
