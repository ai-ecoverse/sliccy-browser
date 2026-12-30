using CrestCore.Application;

namespace CrestCore.Contracts;

#region Types

/// The Capture Window control in BrowserDeveloperToolbar.
public sealed record DeveloperCaptureControl(string Title, string Symbol);

#endregion

/// The full-page actions in BrowserDeveloperCaptureOptions.
public sealed record DeveloperCaptureMenu(CommandContext Context, bool OffersImageClipboard) : Query<MenuAnswer> {
    #region Static Variables

    private static readonly DeveloperCaptureControl Window = new(MenuLabel.CaptureWindow.Text, "rectangle.inset.filled");

    #endregion

    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) =>
        new(Rows(new CommandPlace(app, Context), OffersImageClipboard));

    internal static DeveloperCaptureControl? Control(DevicePlatform platform) =>
        platform.SupportsDeveloperToolbar && platform.Pages.SupportsFullPageCapture ? Window : null;

    internal static MenuSubmenuRow? Submenu(CommandPlace place, bool offersImageClipboard) {
        if (Control(place.App.Device.Platform) is not { } control) return null;
        var rows = Rows(place, offersImageClipboard);
        return new(MenuLabel.CaptureWindow.Plain(), new SymbolMenuIcon(control.Symbol), rows,
            IsEnabled: rows.Any(row => row.IsEnabled));
    }

    private static IReadOnlyList<MenuActionRow> Rows(CommandPlace place, bool offersImageClipboard) {
        if (Control(place.App.Device.Platform) is null) return [];
        bool canCapture = PageFor(place) is not null;
        return [.. DeveloperCaptureAction.All
            .Where(action => action.IsOffered(offersImageClipboard))
            .Select(action => action.Row(canCapture))];
    }

    internal static CommandPage? PageFor(CommandPlace place) {
        var platform = place.App.Device.Platform;
        if (Control(platform) is null || place.IsShownSpaceLocked
            || place.CommandPage is not { } page || !page.Supports(EngineCapability.FullPageCapture)) return null;
        bool hasSubject = page.Live.Failure is not null
            ? platform.Pages.SupportsFailureCapture
            : page is { HasDocument: true, Live.Url: not null };
        return hasSubject ? page : null;
    }

    #endregion
}
