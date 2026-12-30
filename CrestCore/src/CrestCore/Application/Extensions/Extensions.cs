using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// The extensions of the person's Spaces, on whichever engine keeps them: what
/// each engine installed in each Space's profile, and the installs under way.
/// Every change and install is checked against its Space here before any
/// engine hears of it: only a Space of the person's own workspace, not
/// locked, not being deleted and not a private window's, on an engine that
/// supports `extensions`. The engine owns verification, permissions,
/// updates and execution; the core owns which Spaces may change, where a
/// copy may go and which consent answers a later question. Never saved or
/// synced: each engine lists what it has every time it starts.
internal sealed class Extensions(Device device, Engines engines, Prompts prompts) {
    #region Variables

    /// The person's own workspace, whose Spaces keep extensions; empty while
    /// none is attached, which `Reachable` refuses first.
    internal Guid PersonalWorkspaceId => device.Persistent() is (var workspaceId, _) ? workspaceId : Guid.Empty;

    /// What each engine last listed for each profile.
    private readonly Dictionary<(EngineKind Engine, Guid ProfileId), IReadOnlyList<InstalledExtension>> listed = [];

    /// The installs under way, by install.
    private readonly Dictionary<Guid, ExtensionInstall> installs = [];

    /// Ended installs still showing their result for the reviewing window.
    private readonly Dictionary<Guid, ExtensionInstall> endedReviews = [];

    #endregion

    #region Actions - Intents

    /// Runs one extension intent.
    public void Handle(ExtensionIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    #endregion

    #region Actions - Reports

    /// Applies what an engine reported about extensions.
    public void Report(ExtensionEvent report, Engine engine, CoreTurn turn) => report.Apply(this, engine, turn);

    #endregion

    #region Actions - Access

    /// The Space `spaceId` names, with the engine of `kind`, when the Space's
    /// extensions may change on that engine. Refused with `UnknownSpace` for
    /// a Space the person's own workspace does not hold, `SpaceIsPrivate` for
    /// a private window's, `SpaceBeingDeleted`, `SpaceLocked` while it or a
    /// Space it shares its profile with is locked, `UnregisteredEngine`, and
    /// `EngineLacksCapability` for an engine without `extensions`.
    internal (SpaceState Space, Engine Engine) Reachable(Guid spaceId, EngineKind kind) =>
        Reach(spaceId, kind, out var refusal) ?? throw new Rejected(refusal!);

    /// The refusal `Reachable` would throw for `spaceId` on `kind`, or null
    /// when the Space's extensions may change there.
    internal Rejection? Refusal(Guid spaceId, EngineKind kind) =>
        Reach(spaceId, kind, out var refusal) is null ? refusal : null;

    /// The Space and engine `Reachable` answers, or null with the rule that
    /// refuses them.
    private (SpaceState Space, Engine Engine)? Reach(Guid spaceId, EngineKind kind, out Rejection? refusal) {
        var workspace = device.Persistent()?.Authority;
        var space = workspace?.Current.Space(spaceId);
        var engine = engines.Registered(kind);
        refusal = workspace is null || space is null
            ? device.IsPrivate(spaceId) ? new SpaceIsPrivate(spaceId) : new UnknownSpace(spaceId)
            : workspace.IsDeleting(spaceId) ? new SpaceBeingDeleted(spaceId)
            : workspace.IsLocked(space) ? new SpaceLocked(spaceId)
            : engine is null ? new UnregisteredEngine(kind)
            : !engine.Supports(EngineCapability.Extensions) ? new EngineLacksCapability(kind, EngineCapability.Extensions)
            : null;
        return refusal is null ? (space!, engine!) : null;
    }

    #endregion

    #region Actions - Listing

    /// What `engine` last listed for `profileId`, or null before it listed it.
    internal IReadOnlyList<InstalledExtension>? Listed(Engine engine, Guid profileId) =>
        listed.GetValueOrDefault((engine.Kind, profileId));

    /// Whether `engine` listed `extensionId` in `profileId`.
    private bool Has(Engine engine, Guid profileId, string extensionId) =>
        Listed(engine, profileId)?.Any(extension => extension.Id == extensionId) == true;

    /// Publishes what `engine` holds for `profileId` as far as the core
    /// knows it, and asks the engine to list it again and follow it.
    internal void List(Engine engine, Guid profileId, CoreTurn turn) {
        if (Listed(engine, profileId) is { } known) Publish(engine, profileId, known, turn.Changes);
        turn.Issue(engine, new ListEngineExtensions(profileId));
    }

    /// Keeps what `engine` listed for `profileId`, and publishes it.
    internal void Record(Engine engine, Guid profileId, IReadOnlyList<InstalledExtension> extensions, ChangeFeed changes) {
        listed[(engine.Kind, profileId)] = extensions;
        Publish(engine, profileId, extensions, changes);
    }

    /// Publishes `extensions` when one of the person's own Spaces browses
    /// with `profileId` and no locked Space does, since a locked Space's
    /// extensions are its grant's to reveal.
    private void Publish(Engine engine, Guid profileId, IReadOnlyList<InstalledExtension> extensions, ChangeFeed changes) {
        if (device.Persistent()?.Authority.Current.Spaces.Any(space => space.ProfileId == profileId) == true
            && device.LockedSpace(profileId) is null)
            changes.Publish(new InstalledExtensionsChanged(engine.Kind, profileId, extensions));
    }

    #endregion

    #region Actions - Copies

    /// The Spaces a copy of `extensionId` from `source` may go to on
    /// `engine`: one for each profile other than `source`'s, a group's
    /// primary standing for the group, of a Space within reach, and none
    /// whose profile already has the extension.
    internal ExtensionCopyDestinationList Destinations(SpaceState source, Engine engine, string extensionId) {
        var targets = CopyTargets(source);
        return new([.. targets.Where(space => !Has(engine, space.ProfileId, extensionId)).Select(space => space.Id)],
            Listed: targets.All(space => Listed(engine, space.ProfileId) is not null));
    }

    /// One Space for each profile a copy from `source` could go to: the
    /// person's own Spaces within reach that browse with another profile,
    /// each group's primary in place of its Sub-Spaces, in the order the
    /// workspace keeps them.
    private IReadOnlyList<SpaceState> CopyTargets(SpaceState source) {
        if (device.Persistent()?.Authority is not { } workspace) return [];
        return [.. workspace.Current.Spaces
            .Where(space => space.ProfileId != source.ProfileId && !workspace.IsDeleting(space.Id) && !workspace.IsLocked(space))
            .GroupBy(space => space.ProfileId)
            .Select(group => group.FirstOrDefault(space => space.OwnProfileId == space.ProfileId) ?? group.First())];
    }

    #endregion

    #region Actions - Installs

    /// The install `installId` names while it runs on `engine`, or null.
    internal ExtensionInstall? Running(Guid installId, Engine engine) =>
        installs.TryGetValue(installId, out var install) && ReferenceEquals(install.Engine, engine) ? install : null;

    /// Starts `install`: the engine lists every profile it may go to, so the
    /// copies can tell which already have the extension, and downloads the
    /// package through the first Space's profile. A repeated install changes
    /// nothing.
    internal void Start(ExtensionInstall install, SpaceState source, CoreTurn turn) {
        if (endedReviews.ContainsKey(install.Id) || !installs.TryAdd(install.Id, install)) return;
        foreach (var profileId in CopyTargets(source).Select(space => space.ProfileId).Prepend(source.ProfileId))
            turn.Issue(install.Engine, new ListEngineExtensions(profileId));
        turn.Issue(install.Engine, new DownloadExtension(install.Id, source.ProfileId, install.ExtensionId));
        turn.Changes.Publish(new ExtensionInstallChanged(install.State));
    }

    /// Installs the package in the next Space `install` goes to, or ends it
    /// once none is left. The first Space must still be within reach; a copy
    /// leaves out a Space out of reach now, a profile the install already
    /// put the extension in, and one that already has it, as a pre-approved
    /// install does for its first Space too.
    internal void Advance(ExtensionInstall install, CoreTurn turn) {
        while (install.TryNext(out var spaceId, out var first)) {
            if (Reach(spaceId, install.Engine.Kind, out _)?.Space is not { } space) {
                if (!first) continue;
                End(install, ExtensionInstallFailure.SpaceUnavailable, turn);
                return;
            }
            if (install.Holds(space.ProfileId)
                || (!first || install.PreApproved) && Has(install.Engine, space.ProfileId, install.ExtensionId)
                || !first && !StillOffers(install, space)) continue;
            install.Begin(space.Id, space.ProfileId, first);
            turn.Issue(install.Engine, new InstallExtensionPackage(install.Id, space.ProfileId));
            return;
        }
        End(install, failure: null, turn);
    }

    /// The copies `chosen` names that `install` may make: for a review a
    /// window shows, only the Spaces its consent offered when it was asked,
    /// each once, whatever may take a copy since; for an
    /// install `InstallExtension` began, every one, as each is checked when
    /// its turn comes.
    private IReadOnlyList<Guid> Chosen(ExtensionInstall install, IReadOnlyList<Guid> chosen) =>
        install.Owner is null ? chosen : [.. chosen.Where(install.Offered.Contains).Distinct()];

    /// The copies a review's consent shows now: those it offered when it was
    /// asked that may still take a copy. A Space that could take one only
    /// since is not shown, and an answer naming it makes no copy there.
    private ExtensionCopyDestinationList Offering(ExtensionInstall install) {
        var now = Copies(install);
        return now with { SpaceIds = [.. now.SpaceIds.Where(install.Offered.Contains)] };
    }

    /// Whether a review a window shows may still copy its extension to
    /// `space`, which its source Space's copies may go to now. An install
    /// `InstallExtension` began is checked only as `Advance` checks every
    /// copy.
    private bool StillOffers(ExtensionInstall install, SpaceState space) =>
        install.Owner is null
        || Reach(install.SpaceId, install.Engine.Kind, out _)?.Space is { } source && CopyTargets(source).Any(target => target.Id == space.Id);

    /// Forgets the question each review a window shows asked once its engine
    /// withdrew it, so nothing later declines a question no engine waits on,
    /// and the review shows that the package is being prepared again. An
    /// install `InstallExtension` began keeps what it asked, as it always has.
    internal void Unasked(ChangeFeed changes) {
        foreach (var install in installs.Values)
            if (install.Owner is not null && install.AskingPromptId is { } promptId && !prompts.WaitingPrompts.ContainsKey(promptId)) {
                install.Withdrawn();
                changes.Publish(new ExtensionInstallChanged(install.State));
            }
    }

    /// Refuses a bare start or cancel of the install `installId` names with
    /// `ExtensionInstallNeedsReview` where the platform installs only through
    /// a review a window shows. `BeginExtensionReview` and
    /// `CancelExtensionReview` reach `Review` and `Cancel` themselves and
    /// never come here.
    internal void RequireBare(Guid installId) {
        if (device.Platform.Prompts.AnswersOnlyThroughWindows) throw new Rejected(new ExtensionInstallNeedsReview(installId));
    }

    /// The install `installId` names while it runs, or null.
    internal ExtensionInstall? Running(Guid installId) => installs.GetValueOrDefault(installId);

    /// The engine asks whether to install `question`'s package for `install`.
    /// A copy whose question asks for the consent already given is answered
    /// with it, and any other declined; a pre-approved install takes its
    /// first question as its consent; otherwise the person is asked.
    internal void Ask(ExtensionInstall install, Guid promptId, ExtensionInstallQuestion question, CoreTurn turn) {
        if (install.Consent is { } consent) {
            turn.Issue(install.Engine,
                new SettleExtensionInstall(promptId, question.IsCoveredBy(consent.Question), consent.WithholdsSiteAccess));
            return;
        }
        if (install.PreApproved) {
            install.Approve(question, question.WithholdsSiteAccess);
            turn.Issue(install.Engine, new SettleExtensionInstall(promptId, Accepted: true, question.WithholdsSiteAccess));
            turn.Changes.Publish(new ExtensionInstallChanged(install.State));
            return;
        }
        var declining = new SettleExtensionInstall(promptId, Accepted: false, WithholdsSiteAccess: false);
        if (!prompts.Raised(install.Engine, promptId, pageId: null, question, declining, turn,
                context => ConsentSurface(install, question, context), owner: install.Owner)) return;
        install.Ask(promptId, question, Copies(install).SpaceIds);
        turn.Changes.Publish(new ExtensionInstallAsked(promptId, install.Id, question));
        turn.Changes.Publish(new ExtensionInstallChanged(install.State));
    }

    /// The person's answer to the question an install waits on. Refused with
    /// `UnknownPrompt` for a prompt that no longer waits, and
    /// `PromptAnswerMismatch` for one that asks something else. When they
    /// accept, the copies go to `CopySpaceIds`, each checked when its turn
    /// comes.
    internal void Answer(AnswerExtensionInstall answer, CoreTurn turn) {
        prompts.Answer<ExtensionInstallQuestion>(answer.PromptId,
            new SettleExtensionInstall(answer.PromptId, answer.Accepted, answer.WithholdsSiteAccess), turn);
        if (installs.Values.FirstOrDefault(install => install.AskingPromptId == answer.PromptId) is not { } asking) return;
        asking.Answer(answer.Accepted, answer.WithholdsSiteAccess, Chosen(asking, answer.CopySpaceIds));
        turn.Changes.Publish(new ExtensionInstallChanged(asking.State));
    }

    /// Ends `install`, done when `failure` is null: a question it still waits
    /// on is declined, the engine discards its package, and the core
    /// publishes how it ended.
    internal void End(ExtensionInstall install, ExtensionInstallFailure? failure, CoreTurn turn, bool reviewDismissed = false) {
        if (!installs.Remove(install.Id)) return;
        if (install.AskingPromptId is { } promptId) {
            prompts.Settle(promptId, turn.Changes);
            turn.Issue(install.Engine, new SettleExtensionInstall(promptId, Accepted: false, WithholdsSiteAccess: false));
        }
        install.End(failure);
        if (!reviewDismissed && device.Platform.ExtensionReviews.KeepsEnded && install.Owner is { } owner
            && device.OpenWindow(owner.WindowId)?.WorkspaceId == owner.WorkspaceId)
            endedReviews.Add(install.Id, install);
        turn.Issue(install.Engine, new EndExtensionInstall(install.Id));
        turn.Changes.Publish(new ExtensionInstallChanged(install.State));
    }

    /// Stops the install `installId` names, as the person canceling it. One
    /// that already ended changes nothing.
    internal void Cancel(Guid installId, CoreTurn turn) {
        if (installs.GetValueOrDefault(installId) is { } install)
            End(install, ExtensionInstallFailure.Canceled, turn, reviewDismissed: true);
    }

    /// Ends each install whose first Space went out of reach before it was
    /// done, as a Space that locked or began to be deleted. A copy whose Space
    /// went out of reach is skipped and the install moves on, as a copy that
    /// failed is. The engine finishes an install it already began, and the
    /// core ignores it. Then each review ends as `PruneReviews` ends it.
    public void Prune(CoreTurn turn) {
        foreach (var install in installs.Values.ToArray()) {
            var sourceGone = install.InstalledCount == 0 && Reach(install.SpaceId, install.Engine.Kind, out _) is null;
            var targetGone = install.InstallingSpaceId is { } target && Reach(target, install.Engine.Kind, out _) is null;
            if (sourceGone || targetGone && install.InstallingFirst) {
                End(install, ExtensionInstallFailure.SpaceUnavailable, turn);
            } else if (targetGone) {
                install.Skipped();
                Advance(install, turn);
            }
        }
        PruneReviews(turn);
    }

    /// Cancels each review the person has not consented to yet whose window
    /// closed, or whose store listing's page went or moved to another
    /// engine, window or Space; after consent the install finishes the copies
    /// the person chose. Only an install `BeginExtensionReview` began has a
    /// review: one `InstallExtension` begins has no owner, and nothing here
    /// touches it.
    public void PruneReviews(CoreTurn turn) {
        foreach (var install in installs.Values.ToArray())
            if (install.Consent is null && install.Owner is { } owner && !Reviewable(owner, install.Engine))
                End(install, ExtensionInstallFailure.Canceled, turn, reviewDismissed: true);
        foreach (var (id, install) in endedReviews.ToArray())
            if (install.Owner is { } owner && (device.OpenWindow(owner.WindowId)?.WorkspaceId != owner.WorkspaceId
                || device.Platform.ExtensionReviews.ProtectsEndedReviewSpaces && ReviewSpaceIsGone(owner)))
                endedReviews.Remove(id);
    }

    /// Whether the review's Space has gone or is leaving its workspace.
    private bool ReviewSpaceIsGone(PromptOwner owner) =>
        device.Attached(owner.WorkspaceId) is not { } workspace || workspace.Current.ViewedSpace(owner.SpaceId) is null
        || workspace.IsDeleting(owner.SpaceId);

    /// Whether a review `owner` holds may still be answered: its window is
    /// open, and its store listing's page, where it began on one, still
    /// lives on `engine` in that window and Space.
    private bool Reviewable(PromptOwner owner, Engine engine) =>
        device.OpenWindow(owner.WindowId) is not null
        && (!device.Platform.ExtensionReviews.ListsAcrossSpaces || device.OpenWindow(owner.WindowId)?.WorkspaceId == owner.WorkspaceId)
        && (owner.PageId is not { } pageId || prompts.Asking(pageId) is { } page && ReferenceEquals(page.Engine, engine) && owner.StillHolds(page));

    #endregion

    #region Actions - Reviews

    /// Starts `install` for the review its owner holds: the window `WindowId`
    /// names, over the person's own workspace, and, where it began on a store
    /// listing, that listing's page, which must live on the install's engine
    /// in that window and Space. Refused with `WindowNotOpen`, and with
    /// `ExtensionReviewPageMismatch` for a page that does not.
    internal void Review(ExtensionInstall install, SpaceState source, CoreTurn turn) {
        var owner = install.Owner!;
        if (device.OpenWindow(owner.WindowId) is not { } window || window.WorkspaceId != owner.WorkspaceId)
            throw new Rejected(new WindowNotOpen(owner.WindowId));
        if (owner.PageId is { } pageId && !Reviewable(owner, install.Engine)) throw new Rejected(new ExtensionReviewPageMismatch(pageId));
        Start(install, source, turn);
    }

    /// The reviews `window` lists. Windows puts a waiting consent first,
    /// with other reviews listed oldest first.
    internal IEnumerable<RoutedExtensionReview> Reviews(PromptWindow window) =>
        installs.Values.Where(install => install.Owner is { } owner && window.Lists(owner))
            .Concat(endedReviews.Values.Where(install => install.Owner is { } owner && ListsEndedReview(window, owner)))
            .OrderByDescending(install => device.Platform.ExtensionReviews.PrioritizesWaiting
                && install.AskingPromptId is { } promptId && prompts.WaitingPrompts.ContainsKey(promptId))
            .ThenBy(install => install.Arrival)
            .Select(install => new RoutedExtensionReview(install.Owner!.WindowId, install.Owner.SpaceId,
                install.Owner.PageId, install.State,
                install.Stage.Review(install, window.Context(install.AskingPromptId ?? install.Id, install.Owner, address: null))));

    /// Finished reviews belong to the window and honor the Space's access on Windows.
    private bool ListsEndedReview(PromptWindow window, PromptOwner owner) =>
        device.Platform.ExtensionReviews.ProtectsEndedReviewSpaces ? window.Lists(owner) : window.IsReviewWindow(owner);

    /// Puts away a finished review only from the window that lists it.
    internal bool Acknowledge(Guid installId, PromptWindow window, ChangeFeed changes) {
        if (!endedReviews.TryGetValue(installId, out var install)) return false;
        if (install.Owner is not { } owner || !ListsEndedReview(window, owner))
            throw new Rejected(new ExtensionReviewNotInWindow(installId, window.Id));
        endedReviews.Remove(installId);
        changes.Publish(new PromptSettled(installId));
        return true;
    }

    /// Describes the consent and names only the copy destinations it offers.
    private PromptSurface ConsentSurface(ExtensionInstall install, ExtensionInstallQuestion question, PromptContext context) {
        var copies = Offering(install);
        var spaces = device.Persistent()?.Authority.Current;
        IReadOnlyList<ExtensionConsentDestination> destinations = [];
        if (device.Platform.ExtensionReviews.ListsAcrossSpaces && spaces is not null)
            destinations = [.. copies.SpaceIds
                .Select(id => spaces.ViewedSpace(id))
                .OfType<SpaceState>()
                .Select(space => new ExtensionConsentDestination(space.Id, PromptLiteral.SpaceName.Text(space.Settings.Name)))];
        return install.ConsentSurface(question, context, copies, destinations);
    }

    /// The Spaces a copy of `install`'s extension may go to now, or none
    /// while its first Space is out of reach.
    private ExtensionCopyDestinationList Copies(ExtensionInstall install) =>
        Reach(install.SpaceId, install.Engine.Kind, out _)?.Space is { } source
            ? Destinations(source, install.Engine, install.ExtensionId) : new([], Listed: false);

    #endregion
}
