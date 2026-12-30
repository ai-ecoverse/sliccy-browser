namespace CrestCore.Contracts;

/// The parts of a tab's row too short across for them to lie on it, floated
/// out of it as one cluster toward the window's middle and laid along the
/// line its holder's rows run: where the cluster stands, where each part
/// stands in it, in the order the row offers them, and where the row they
/// come out of stands.
public sealed record CarryFloatingParts(LayoutFrame Frame, IReadOnlyList<LayoutFrame> Parts, LayoutFrame Row) {
    #region Actions - Reflecting

    /// The cluster as `CarryScene.Reflected` turns the scene it floats over,
    /// its parts in the order they were. Its own inverse.
    internal CarryFloatingParts Reflected() => new(Frame.Reflected(), [.. Parts.Select(part => part.Reflected())], Row.Reflected());

    #endregion
}
