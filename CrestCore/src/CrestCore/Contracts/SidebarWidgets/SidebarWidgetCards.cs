namespace CrestCore.Contracts;

/// Accepted media publication for a resident tab in a non-private workspace.
public sealed record SidebarWidgetMedia(Guid PageId, string Document, ulong Ordinal, string? OwnerTitle,
    string? Title, string? Artist, string? Album, MediaPlaybackState Playback, bool Muted,
    IReadOnlyList<MediaSessionAction> Actions, bool Dismissed);

/// Update facts supplied by the installation's updater, with what it can do
/// now. A null snapshot means the updater has no phase to present. A release
/// that is only on the website has its page in `InformationUrl`. `IsTest`
/// marks one that a test made up.
public sealed record SidebarWidgetUpdate(UpdateStep Step, string? Title, string? Version, string? Build,
    string? Message, double? Progress, bool Hidden, bool CanSkip, bool CanDownload, bool CanCancel, bool CanRestart,
    bool CanRetry, bool IsInformationOnly, string? InformationUrl, bool IsTest);

/// A card in the window's deck. Artwork stays with the engine publication it
/// arrived on, identified by the playing page and document. `Description`
/// names the card in the deck's page indicator.
public sealed record SidebarWidgetCard(string Id, SidebarWidgetKind Kind, SidebarWidgetText Description,
    SidebarWidgetAction? Corner, NowPlayingWidgetCard? Media, SoftwareUpdateWidgetCard? Update);

/// What plays. `Title` is what the page calls it, and `ShortTitle` the one
/// line that stands for the card where there is no room for the tab's name.
public sealed record NowPlayingWidgetCard(Guid PageId, string Document, SidebarWidgetText OwnerTitle, SidebarWidgetText Title,
    SidebarWidgetText ShortTitle, string? Detail, SidebarWidgetText OwnerLabel, SidebarWidgetText MediaLabel,
    SidebarWidgetAction? Mute, IReadOnlyList<SidebarWidgetAction> Transport);

/// Where an update stands. `MainAction` is the one a card too small for all
/// of `Actions` shows.
public sealed record SoftwareUpdateWidgetCard(SidebarWidgetText Title, string? Version, SidebarWidgetText? VersionLine,
    SidebarWidgetText Status, string? Message, bool IsWorking, double? Progress, SidebarWidgetAction? ReleaseNotes,
    IReadOnlyList<SidebarWidgetAction> Actions, SidebarWidgetAction? MainAction, string? InformationUrl, bool IsTest);

/// Visible cards in carousel order and their insertion order for the next
/// reconciliation.
public sealed record SidebarWidgetDeck(IReadOnlyList<SidebarWidgetCard> Cards, IReadOnlyList<string> Insertions,
    string? SelectedId);
