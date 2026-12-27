namespace CrestCore.Application;

/// The tabs an intent lets go of in one Space, as the session stands when it
/// is read. Their pages are asked in this order, and `Pages.Affected` says
/// which pages those are.
/// `SpaceId`: The Space that holds the tabs.
/// `Closing`: The tabs that leave the sidebar, whose pages go in every window.
/// `Unloading`: The tabs that stay in the sidebar and only put their pages away.
internal sealed record TabDismissal(Guid SpaceId, IReadOnlyList<Guid> Closing, IReadOnlyList<Guid> Unloading) {
    #region Variables

    /// Every tab the dismissal lets go of.
    internal IReadOnlyList<Guid> TabIds => [.. Closing, .. Unloading];

    #endregion

    #region Actions - Comparing

    /// Whether `other` lets go of the same tabs in the same way, so what the
    /// pages agreed to is still what would happen.
    internal bool Matches(TabDismissal other) => SpaceId == other.SpaceId && Closing.ToHashSet().SetEquals(other.Closing)
        && Unloading.ToHashSet().SetEquals(other.Unloading);

    #endregion
}
