using CrestCore.Application;

namespace CrestCore.Contracts;

/// Reconciles the sidebar's window-independent widget deck. It selects the
/// latest arrival, otherwise keeps the selected card until it leaves or the
/// person chooses another.
public sealed record SidebarWidgets(DevicePlatform Platform, bool IsPrivate, AppPreferences Preferences,
    IReadOnlyList<SidebarWidgetMedia> Media, SidebarWidgetUpdate? Update, IReadOnlyList<string> PreviousInsertions,
    string? SelectedId, string? RequestedId) : StandaloneQuery<SidebarWidgetDeck> {
    #region Actions - Answering

    internal override SidebarWidgetDeck Answer(StandaloneContext context) {
        if (IsPrivate) return new([], [], null);

        var cards = new List<(int Order, ulong Ordinal, SidebarWidgetCard Card)>();
        var updates = SidebarWidgetKind.SoftwareUpdate;
        if (Platform.Updates.SupportsSoftwareUpdates && Update is { Hidden: false, Step.WidgetStatus: not null } update)
            cards.Add((updates.Order, 0, UpdateCard(updates, update)));

        var media = SidebarWidgetKind.NowPlaying;
        if (media.IsEnabled(Preferences)) {
            foreach (var session in Media.Where(session => !session.Dismissed))
                cards.Add((media.Order, session.Ordinal, MediaCard(media, session)));
        }

        var ordered = cards.OrderBy(entry => entry.Order).ThenBy(entry => entry.Ordinal)
            .ThenBy(entry => entry.Card.Id, StringComparer.Ordinal).Select(entry => entry.Card).ToArray();
        var visible = ordered.Select(card => card.Id).ToHashSet(StringComparer.Ordinal);
        var previouslyVisible = PreviousInsertions.ToHashSet(StringComparer.Ordinal);
        var arrivals = cards.Where(entry => !previouslyVisible.Contains(entry.Card.Id))
            .OrderBy(entry => entry.Ordinal).ThenBy(entry => entry.Card.Id, StringComparer.Ordinal)
            .Select(entry => entry.Card.Id).ToArray();
        var insertions = PreviousInsertions.Where(visible.Contains).Concat(arrivals).ToArray();
        var selected = RequestedId is { } requested && visible.Contains(requested) ? requested
            : arrivals.LastOrDefault()
                ?? (SelectedId is { } current && visible.Contains(current) ? current : insertions.LastOrDefault());
        return new(ordered, insertions, selected);
    }

    private static SidebarWidgetCard MediaCard(SidebarWidgetKind kind, SidebarWidgetMedia media) {
        var ownerTitle = Text(media.OwnerTitle);
        var title = Text(media.Title);
        var owner = ownerTitle ?? new SidebarWidgetLabelText(SidebarWidgetLabel.MediaTab);
        var shortTitle = title ?? ownerTitle ?? new SidebarWidgetLabelText(SidebarWidgetLabel.UntitledMedia);
        string detail = string.Join(" · ", new[] { media.Artist, media.Album }.Where(part => !string.IsNullOrWhiteSpace(part))
            .Select(part => part!.Trim()));
        var transport = new List<SidebarWidgetAction>();
        if (media.Actions.Contains(MediaSessionAction.PreviousTrack)) transport.Add(SidebarWidgetAction.PreviousTrack);
        if (media.Playback == MediaPlaybackState.Playing && media.Actions.Contains(MediaSessionAction.Pause))
            transport.Add(SidebarWidgetAction.Pause);
        else if (media.Actions.Contains(MediaSessionAction.Play))
            transport.Add(SidebarWidgetAction.Play);
        if (media.Actions.Contains(MediaSessionAction.NextTrack)) transport.Add(SidebarWidgetAction.NextTrack);
        var mute = media.Playback == MediaPlaybackState.None ? null
            : media.Muted ? SidebarWidgetAction.Unmute : SidebarWidgetAction.Mute;
        return new($"{kind.Name}:{media.PageId:D}:{media.Document}", kind,
            new SidebarWidgetNamedText(SidebarWidgetLabel.NowPlayingTab, owner), SidebarWidgetAction.HideNowPlaying,
            new(media.PageId, media.Document, owner, title ?? new SidebarWidgetLabelText(SidebarWidgetLabel.MediaFromTab),
                shortTitle, detail.Length == 0 ? null : detail, new SidebarWidgetNamedText(SidebarWidgetLabel.ShowTab, owner),
                new SidebarWidgetNamedText(SidebarWidgetLabel.ShowTabPlaying, shortTitle), mute, transport), null);
    }

    private static SidebarWidgetCard UpdateCard(SidebarWidgetKind kind, SidebarWidgetUpdate update) {
        var step = update.Step;
        SidebarWidgetAction[] actions = [.. step.WidgetActions.Where(action => action.IsOffered(update))];
        SidebarWidgetText? versionLine = (Text(update.Version), Text(update.Build)) switch {
            ( { } version, { } build) when version != build =>
                new SidebarWidgetPairText(SidebarWidgetLabel.VersionAndBuild, version, build),
            ( { } version, _) => new SidebarWidgetNamedText(SidebarWidgetLabel.Version, version),
            (_, { } build) => new SidebarWidgetNamedText(SidebarWidgetLabel.Build, build),
            _ => null
        };
        return new($"{kind.Name}:{update.Build ?? update.Version ?? "available"}", kind,
            new SidebarWidgetLabelText(SidebarWidgetLabel.UpdateAvailable), step.WidgetCanHide ? SidebarWidgetAction.HideUpdate : null,
            null,
            new(step.UsesReleaseTitle ? Text(update.Title) ?? new SidebarWidgetLabelText(SidebarWidgetLabel.CrestUpdate)
                    : new SidebarWidgetStepTitleText(step),
                update.Version, versionLine,
                update.IsInformationOnly && step.UsesReleaseTitle ? new SidebarWidgetLabelText(SidebarWidgetLabel.WebsiteRelease)
                    : new SidebarWidgetStepStatusText(step),
                step.WidgetShowsMessage ? update.Message : null, step.IsWorking,
                step.IsTransferring ? update.Progress : null,
                update.Version is null ? null : SidebarWidgetAction.OpenReleaseNotes, actions,
                actions.LastOrDefault(action => action.IsProminent && action != SidebarWidgetAction.ViewRelease),
                update.InformationUrl, update.IsTest));
    }

    private static SidebarWidgetText? Text(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : new SidebarWidgetLiteralText(value.Trim());

    #endregion
}
