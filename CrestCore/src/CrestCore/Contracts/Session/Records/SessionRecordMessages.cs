namespace CrestCore.Contracts;

#region Rejections

/// The Space keeps no archived tab to reopen.
public sealed record NoArchivedTabs(Guid SpaceId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This Space has no closed tabs.";

    #endregion
}

/// The Space's archive holds no tab with this identity.
public sealed record UnknownArchivedTab(Guid TabId) : Rejection;

#endregion
