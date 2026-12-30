using CrestCore.Application;

namespace CrestCore.Contracts;

/// The complete Site Controls panel for a page the asking window currently hosts.
/// Refused when the window or page went away, or its Space may not be shown.
[RefreshedBy(
    typeof(PageChanged), typeof(PageRemoved), typeof(WindowChanged), typeof(WindowClosed),
    typeof(WorkspaceChanged), typeof(SpaceSettingsChanged), typeof(SpaceLockChanged), typeof(SitePermissionsChanged),
    typeof(FilterListsChanged), typeof(SiteContentBlockingChanged), typeof(EnginesChanged), typeof(ShortcutsChanged),
    typeof(SiteControlTopActionsChanged), typeof(DownloadUpdated), typeof(DownloadsRemoved), typeof(PagePreferencesChanged),
    typeof(SiteZoomChanged))]
public sealed record SiteControls(Guid WindowId, Guid PageId, bool HasCertificate, CommandPageFacts? PageFacts = null) : Query<SiteControlsContent> {
    #region Actions - Answering

    /// Prepares all rows together so saved site decisions appear on the first frame.
    internal override SiteControlsContent Answer(CrestApp app) {
        if (SiteControlTarget.VisiblePage(app, WindowId, PageId) is not { } page)
            throw new Rejected(new UnknownPage(PageId));
        var target = SiteControlTarget.Capture(page);
        var host = target.Origin is { } site ? SiteControlDisplayText.FromHost(site.Host) : null;
        var title = SiteControlDisplayText.From(page.SiteControlTitle);
        SettingsText heading = !string.IsNullOrEmpty(title) ? new SettingsLiteralText(Text: title)
            : host is { Length: > 0 } visibleHost ? new SettingsLiteralText(Text: visibleHost)
            : new SiteControlLabelText(Label: SiteControlLabel.Controls);
        bool showsExtensions = !page.SiteControlShowsError && page.Engine.Supports(EngineCapability.Extensions) && !app.Device.IsPrivate(page.SpaceId);
        var context = new CommandContext(WindowId, PageId, InterfaceLayoutDirection.LeftToRight, PageFacts);
        var place = new CommandPlace(app, context);
        var blocking = Blocking(app, page, target);
        var permissions = Permissions(app, target);
        var panel = SiteControlNavigation.Read(app, page, target, place, showsExtensions, blocking, permissions);
        return new(
            Target: target,
            Heading: heading,
            Host: host,
            Connection: page.SiteConnection(origin: target.Origin, hasCertificate: HasCertificate),
            Blocking: blocking,
            Permissions: permissions,
            Actions: panel.TopActions,
            DataActions: DataActions(target),
            Install: showsExtensions ? Listing(app, page, target) : null,
            ShowsExtensions: showsExtensions,
            Navigation: panel.Navigation);
    }

    /// Uses the content blocking ledger to decide whether the toggle applies and its current setting.
    private static SiteBlockingReading? Blocking(CrestApp app, Page page, SiteControlTarget target) {
        if (target.Origin is not { } origin || !page.Engine.Supports(EngineCapability.ContentBlocking)
            || !app.Device.Blocks(page.SpaceId, origin: null)) return null;
        bool blocks = app.Device.Blocks(page.SpaceId, origin);
        return new(
            Title: new SiteControlLabelText(Label: SiteControlLabel.Blocking),
            AccessibilityTitle: new SiteControlNamedText(Label: blocks ? SiteControlLabel.TurnOffBlocking : SiteControlLabel.TurnOnBlocking,
                Argument: SiteControlDisplayText.FromHost(origin.Host)),
            Switch: new SettingsSwitchControl(IsOn: blocks, Toggle: new SettingsImmediateCommit(
                Intent: new SetPageBlocking(Target: target, Blocks: !blocks))));
    }

    /// Reads the current Space's choices through the same ledger the permission menu writes.
    private static IReadOnlyList<PanelPermissionReading> Permissions(CrestApp app, SiteControlTarget target) =>
        target.Origin is { } origin
            ? [.. SitePermission.All.Where(permission => permission.Platforms.Contains(app.Device.Platform))
                .Select(permission => Permission(app, target, origin, permission))]
            : [];

    /// Composes the accessible name from the localized permission and current
    /// decision. It names the details whose own choice decides beside the
    /// site's, as the apps a site's links open without asking or never open.
    private static PanelPermissionReading Permission(CrestApp app, SiteControlTarget target, SiteOrigin origin, SitePermission permission) {
        var decision = app.Device.Answer(new SiteDecision(SpaceId: target.SpaceId, Origin: origin, Permission: permission, Detail: null)).Decision;
        SettingsText selected = decision.Asks || permission.FollowsAppSettings && decision.Grants
            ? new SiteControlPermissionAsk(Permission: permission)
            : new SiteControlDecisionTitle(Decision: decision);
        SettingsText[] details = [
            .. Named(app.Device.DecidingDetails(target.SpaceId, origin, permission, grants: true), SiteControlLabel.Allowed,
                SettingsLabel.AppsAllowed),
            .. Named(app.Device.DecidingDetails(target.SpaceId, origin, permission, grants: false), SiteControlLabel.Blocked,
                SettingsLabel.AppsBlocked)];
        if (details.Length > 0) selected = new SettingsJoinedText(TextJoinStyle.MiddleDot, [selected, .. details]);
        return new(
            Permission: permission,
            Selection: selected,
            AccessibilityTitle: new SiteControlPairText(Label: SiteControlLabel.PermissionSelection,
                First: new SiteControlPermissionTitle(Permission: permission), Second: selected),
            Menu: new SiteControlsPermissionMenu(Target: target, Permission: permission));
    }

    /// How `details` read beside the site's own choice: the one detail with
    /// `one`, several as a count with `many`, or nothing.
    private static IEnumerable<SettingsText> Named(IReadOnlyList<string> details, SiteControlLabel one, SettingsLabel many) =>
        details.Count switch {
            0 => [],
            1 => [new SiteControlNamedText(Label: one, Argument: details[0])],
            _ => [new SettingsCountText(many, details.Count)],
        };

    /// Site data is available only for a site, and uses the existing category offerings.
    private static IReadOnlyList<SiteControlDataAction> DataActions(SiteControlTarget target) =>
        target.Origin is null ? [] : [.. BrowsingDataCategory.All.Where(category => category.ClearsBySite).Select(category =>
            new SiteControlDataAction(Title: new SiteControlDataTitle(Category: category), Symbol: category.Symbol,
                Request: new ClearPageSiteData(Target: target, Category: category, RequestId: Guid.Empty),
                Subtitle: category == BrowsingDataCategory.SiteData ? SiteControlLabel.ClearsSignIn : null))];

    /// The existing extensions authority decides whether this Space may install.
    private static StoreListingInstall? Listing(CrestApp app, Page page, SiteControlTarget target) =>
        page.SiteControlListingExtensionId is { } id
            && app.Extensions.Refusal(page.SpaceId, page.Engine.Kind) is null
            ? new(Title: new SiteControlLabelText(Label: SiteControlLabel.InstallExtension), Target: target, ExtensionId: id)
            : null;

    #endregion
}
