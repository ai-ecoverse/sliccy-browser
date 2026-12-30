namespace CrestCore.Contracts;

// Why a command would do nothing where it is asked, one record for each
// reason a person can be told. A command's needs name them, and a reading
// carries the first one missing; a rule an edit refuses by is its own record,
// beside the edit.

#region Places

/// No browser window is open for the command to act in.
public sealed record NoWindowOpen : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Open a window first.";

    #endregion
}

/// The window shows no Space, or the one the caller named is gone.
public sealed record NoSpaceShown : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Open a Space first.";

    #endregion
}

/// No page is shown, such as over a Start Page.
public sealed record NoPageShown : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Open a page first.";

    #endregion
}

/// The page fills the window's edges, which leaves its toolbars no room.
public sealed record NoToolbarRoom : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This window has no room for page toolbars.";

    #endregion
}

/// The page shown belongs to no site, such as a file on this device.
public sealed record NoSiteShown : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This page isn’t on a website.";

    #endregion
}

/// The window browses privately, and the command keeps something or leads
/// into private browsing.
public sealed record UnavailableWhilePrivate : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This doesn’t work in a private window.";

    #endregion
}

/// A Quick Window is in front, which shows its page and nothing else to act on.
public sealed record UnavailableInQuickWindow : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This doesn’t work in a Quick Window.";

    #endregion
}

/// An extension's popup has the keyboard, which keeps its own keys.
public sealed record UnavailableInExtensionPopup : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Close the extension first.";

    #endregion
}

/// The person's layout has no side for a sidebar to stand on.
public sealed record NoSidebarInLayout : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This layout has no sidebar.";

    #endregion
}

/// The layout editor covers the window.
public sealed record LayoutBeingEdited : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Finish customizing the layout first.";

    #endregion
}

#endregion

#region Tabs and Spaces

/// The sidebar shows no other tab to go to.
public sealed record NoOtherTab : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s no other tab.";

    #endregion
}

/// The window has no other tab it used lately, with its page still loaded.
public sealed record NoRecentTab : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s no recent tab to go to.";

    #endregion
}

/// The window can show no other Space.
public sealed record NoOtherSpace : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s no other Space.";

    #endregion
}

/// The tab shown is at its saved address already.
public sealed record AtSavedAddress : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This tab is at its saved address.";

    #endregion
}

/// No tab stands beside the one shown to share the window with it.
public sealed record NoSplitCandidate : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s no tab to split with.";

    #endregion
}

/// The tab shown shares the window with no other.
public sealed record NoSplitShown : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This tab isn’t in a split.";

    #endregion
}

/// Every folder of the Space is closed.
public sealed record NoOpenFolder : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "No folder is open.";

    #endregion
}

#endregion

#region Pages

/// The page has no entry to go back to.
public sealed record NothingToGoBackTo : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s nothing to go back to.";

    #endregion
}

/// The page has no entry to go forward to.
public sealed record NothingToGoForwardTo : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "There’s nothing to go forward to.";

    #endregion
}

/// The page has finished loading.
public sealed record PageNotLoading : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The page isn’t loading.";

    #endregion
}

/// Nothing has been searched for in the page yet.
public sealed record NothingToFindAgain : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Find something in the page first.";

    #endregion
}

/// The page is at the largest or smallest size it goes to.
public sealed record NoZoomLeft : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The page doesn’t zoom any further.";

    #endregion
}

/// The page stands at the size of a device, which has a zoom of its own.
public sealed record ZoomsWithViewport : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The page is shown at a device’s size.";

    #endregion
}

/// Reader finds no article in the page.
public sealed record NothingToRead : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Reader isn’t available for this page.";

    #endregion
}

/// Reader is open, which shows the article and not the page.
public sealed record ReaderOpen : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Hide Reader first.";

    #endregion
}

/// The page can't be captured as it stands.
public sealed record PageNotCapturable : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This page can’t be captured.";

    #endregion
}

/// No extension has anything to open over the page.
public sealed record NoExtensionToOpen : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "No extension opens here.";

    #endregion
}

/// Content blocking is off, for every site or in the page's Space.
public sealed record ContentBlockingOff : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Content blocking is off.";

    #endregion
}

/// The person hid nothing on the page's site.
public sealed record NoBlockedElements : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Nothing is hidden on this site.";

    #endregion
}

#endregion
