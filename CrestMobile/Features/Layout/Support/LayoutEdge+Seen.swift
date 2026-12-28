/// A touch layout's sides are the window's left and right, whichever way it
/// reads, so each goes by the core's own name for it. The Mac's sides turn with
/// the reading direction.
extension LayoutEdge {
    /// The edge as a person sees it, whose name and symbol it goes by.
    var seen: LayoutEdge { self }
}

extension LayoutCorner {
    /// The corner as a person sees it, whose name and symbol it goes by.
    var seen: LayoutCorner { self }
}
