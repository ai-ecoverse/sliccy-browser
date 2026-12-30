namespace CrestCore.Contracts;

#region Models

/// The names a platform gives a folder and a group it has just made, in the
/// person's language, which the person renames at once.
public sealed record NewFolderTitles(string Folder, string Group);

/// The window, page, reading direction, and transient presentation facts a
/// platform passes when asking the core to perform a command, a Site Controls
/// action, or a menu choice. `FolderTitles` names what a menu row makes; the
/// core names it in English without them. `SpaceId` names the Space it is
/// asked in, for one other than the window shows; a Space that is gone is no
/// Space, never another. `InFront` names what stands in front of the tab, in
/// any order, and `On` what the window has turned on, or null where the
/// platform doesn't say. `FromKeys` says a person pressed keys for it, rather
/// than picking it in a menu or the palette.
public sealed record CommandContext(
    Guid? WindowId,
    Guid? PageId,
    InterfaceLayoutDirection LayoutDirection,
    CommandPageFacts? PageFacts = null,
    int? SelectionRevision = null,
    NewFolderTitles? FolderTitles = null,
    Guid? SpaceId = null,
    IReadOnlyList<CommandFront>? InFront = null,
    bool FromKeys = false,
    IReadOnlyList<CommandSwitch>? On = null);

/// Live page and chrome facts owned by the host window that the core does not
/// store itself, used to judge availability and step page zoom when a command
/// or Site Controls action runs.
public sealed record CommandPageFacts(
    bool HasDocument = false,
    double? CurrentZoom = null,
    bool CanToggleReaderMode = false,
    bool IsReaderModeActive = false,
    bool CanFindAgain = false,
    bool HasDeveloperViewport = false,
    bool IsDeveloperModeEnabled = false,
    bool CanCapture = false,
    bool CanOpenNextExtension = false,
    bool CanAddToHomeScreen = false,
    bool CanHideToolbar = false,
    bool LacksToolbarRoom = false);

#endregion

#region Changes

/// The core asks a host window (or the application when `WindowId` is null) to
/// perform `Action`. `PageId` names the page it was asked on outside any
/// window the core knows, such as a Quick Window's, so the platform asks the
/// window that shows it.
public sealed record PlatformActionRequested(Guid? WindowId, PlatformAction Action, Guid? PageId = null) : Change;

#endregion
