namespace CrestCore.Application;

/// The room a window has for pinned tabs in one Space: the `Held` tabs the
/// Space's sidebar shows pinned, and the `Capacity` its layout has places for
/// as it stands for them.
internal sealed record PinRoom(int Held, int Capacity) {
    #region Variables

    /// How many more tabs may be pinned beside those held: the places no pin
    /// fills on the lines the layout's pinned tabs stand in.
    public int Left => Capacity - Held;

    #endregion

    #region Actions - Room

    /// Whether `more` tabs may be pinned beside those held. A Space that holds
    /// more than the layout's size keeps them, and fills the last line they
    /// stand in.
    public bool Holds(int more) => more <= 0 || more <= Left;

    #endregion
}
