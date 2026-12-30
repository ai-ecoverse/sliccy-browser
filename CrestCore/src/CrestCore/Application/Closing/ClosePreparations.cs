using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Prepares to close pages, windows or the app. Each page that would close and
/// that its engine holds is asked in turn whether it may go, one page at a
/// time; the first that asks to stay ends the preparation not allowed. A page
/// that goes meanwhile has nothing to ask, and one that shows another document
/// after it agreed voids the answer, except that closing tabs asks it again.
/// Quitting with downloads in progress then asks the person; a quit they agree
/// to stops the downloads and goes once their engines report them stopped, or
/// after a few seconds without word, and one whose downloads all end while the
/// person is asked has nothing left to ask. A quit allowed tells the device,
/// whose windows then stay the ones the next launch reopens.
internal sealed class ClosePreparations(Device device, Pages pages, Prompts prompts, Downloads downloads,
    EngineDownloads engineDownloads, DataDeletions deletions) {
    #region Types

    /// `reach`: The pages the close would take, read afresh each time. It is
    /// refused once what was asked for no longer stands.
    /// `asksAgain`: Whether a page the close came to take while others
    /// answered, or one that shows another document since it agreed, is asked
    /// in turn. Otherwise it ends the close not allowed.
    internal sealed class Preparation(Guid requestId, bool quits, Func<IReadOnlyList<Guid>> reach, bool asksAgain,
        Action<bool, CoreTurn>? completion) {
        /// What the close goes on to once it settles, whether it is allowed or
        /// not, in place of `CloseReady`. It runs in the turn that settled the
        /// close, not in the one that asked for it.
        public Action<bool, CoreTurn>? Completion { get; } = completion;
        public Guid RequestId { get; } = requestId;
        public bool Quits { get; } = quits;
        public bool Canceled { get; set; }
        public bool AsksAgain { get; } = asksAgain;
        /// The pages still to ask, in order.
        public Queue<Guid> Pending { get; } = new(reach());
        /// Each page asked, with how many documents it had shown when asked.
        public Dictionary<Guid, long> Asked { get; } = [];
        /// The page whose answer the preparation waits for.
        public Guid? Awaiting { get; set; }
        /// The question about downloads in progress, while it waits.
        public Guid? PromptId { get; set; }
        /// The person chose to quit and stop the downloads in progress, and
        /// the quit waits for their engines to stop them.
        public bool StopsDownloads { get; set; }
        /// Ends the wait for the engines to stop the downloads, while it runs.
        public IDisposable? StopLimit { get; set; }

        /// All pages the close covers now, even those that could not be asked
        /// at first, or null once what was asked for no longer stands.
        public IReadOnlyList<Guid>? Reach() {
            try {
                return reach();
            } catch (Rejected) {
                return null;
            }
        }
    }

    #endregion

    #region Static Variables

    /// How long a quit waits for the engines to report the downloads it
    /// stopped. An engine that never does still gets the quit, and asks about
    /// a download it still runs on its own.
    internal static readonly TimeSpan DownloadStopLimit = TimeSpan.FromSeconds(3);

    #endregion

    #region Variables

    private Preparation? underway;

    /// The preparation under way, or null.
    internal Preparation? Underway => underway;

    /// The question about downloads in progress the preparation under way
    /// waits for, or null.
    internal Guid? QuitPromptId => underway?.PromptId;

    /// The pages this device hosts, which a preparation asks.
    internal Pages Pages => pages;

    /// This device's windows and the workspaces they show.
    internal Device Device => device;

    /// Erasing what the engines keep for a profile, which a Space's deletion
    /// waits on.
    internal DataDeletions DataDeletions => deletions;

    #endregion

    #region Actions - Intents

    /// Runs one close intent.
    public void Handle(CloseIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    /// Begins preparing to close `pageIds`, and to quit when `quits`. A close
    /// with no page to ask is ready at once, even while another preparation is
    /// under way. Any other does not go then: where another window shows that
    /// preparation's question, it comes to the front, and otherwise the close is
    /// refused with `ClosePreparationUnderway`.
    internal void Start(Guid requestId, bool quits, IEnumerable<Guid> pageIds, CoreTurn turn,
        Action<bool, CoreTurn>? completion = null) {
        var closing = pageIds.Distinct().ToList();
        if (!quits && closing.All(pageId => Asking(pageId) is null)) {
            if (completion is not null) completion(true, turn);
            else turn.Changes.Publish(new CloseReady(requestId, Allowed: true));
            return;
        }
        if (underway is not null) {
            // The person closes a window while another one asks, so the window that asks comes forward.
            if (completion is null && (underway.Awaiting is { } asking && prompts.HasBeforeUnload(asking) && ShowQuestion(asking, turn)
                || ShowDownloadsQuestion(turn))) {
                turn.Changes.Publish(new CloseReady(requestId, Allowed: false));
                return;
            }
            throw new Rejected(new ClosePreparationUnderway(underway.RequestId));
        }
        underway = new(requestId, quits, () => closing, asksAgain: false, completion);
        Advance(turn);
    }

    internal void CancelQuit(Guid requestId, CoreTurn turn) {
        if (underway is not { Quits: true, Canceled: false } preparation || preparation.RequestId != requestId) return;
        if (preparation.Awaiting is null) {
            Finish(allowed: false, turn);
            return;
        }
        // Keep the in-flight engine check until it answers. Its reply only
        // identifies a page and could otherwise be taken for a later quit's.
        preparation.Canceled = true;
        turn.Changes.Publish(new CloseReady(requestId, Allowed: false));
    }

    #endregion

    #region Actions - Tabs

    /// Asks the pages `intent` would dismiss for window `windowId`, and hands
    /// `commit` what they agreed to, and the window that hears what follows:
    /// the one that asked, or one that shows such a tab when none did. An
    /// answer applies only while the intent would dismiss the same tabs.
    /// `kept` hears that they stay, for whoever waits to know.
    internal void DismissTabs(SessionIntent intent, Guid windowId, CoreTurn turn, Action<CoreTurn, TabDismissal, Guid?> commit,
        Action<CoreTurn>? kept = null) {
        var workspace = device.Workspace(intent.WorkspaceId);
        var dismissal = intent.Dismissal(workspace)!;
        var hearingWindowId = workspace.IssuingWindow(windowId)?.Id ?? dismissal.TabIds
            .SelectMany(tab => device.WindowsShowingTab(workspace.WorkspaceId, tab)).Cast<Guid?>().FirstOrDefault();
        PrepareTabPages(workspace, windowId, () => dismissal.Matches(intent.Dismissal(workspace)!)
                ? pages.Affected(workspace.WorkspaceId, windowId, dismissal)
                : throw new Rejected(new SelectionChanged()),
            turn, answering => commit(answering, dismissal, hearingWindowId), validate: () => {
                if (Device.Refusal(workspace, intent, turn.Now, pages) is { } refusal) throw new Rejected(refusal);
            }, kept);
    }

    /// Asks the live pages `affectedPages` says the operation would discard,
    /// and commits once each of them agreed as it stands then: one that came
    /// while the others answered, or shows another document since, is asked
    /// too. Window `windowId` closing meanwhile ends it. An operation no open
    /// window asked for, as an agent's, waits for its pages alone. While
    /// another close waits for its own answers this one changes nothing and
    /// says nothing, since a question is already in front of the person; an
    /// operation with no page to ask commits at once all the same. `kept`
    /// hears that nothing went, then or once the pages answered.
    internal void PrepareTabPages(NativeSessionAuthority workspace, Guid windowId, Func<IEnumerable<Page>> affectedPages,
        CoreTurn turn, Action<CoreTurn> commit, Action? validate = null, Action<CoreTurn>? kept = null) {
        IReadOnlyList<Guid> Reached() => [.. affectedPages().Where(Dismissible).Select(page => page.Id).Distinct()];
        if (Reached().Count == 0) {
            commit(turn);
            return;
        }
        validate?.Invoke();
        if (underway is not null) {
            kept?.Invoke(turn);
            return;
        }
        var asking = workspace.IssuingWindow(windowId)?.Id;
        underway = new(turn.Ids.Next(), quits: false, () => asking is { } id && workspace.IssuingWindow(id) is null
            ? throw new Rejected(new WindowNotOpen(id)) : Reached(), asksAgain: true, (allowed, answering) => {
                if (!allowed) {
                    kept?.Invoke(answering);
                    return;
                }
                try {
                    commit(answering);
                } catch (Rejected error) {
                    // A save that failed is told; otherwise the Space or selection no longer permits the dismissal.
                    if (error.Rejection is SaveFailed)
                        answering.Changes.Publish(new PlatformActionRequested(asking, new ShowRejectionNotice(error.Rejection)));
                    kept?.Invoke(answering);
                }
            });
        Advance(turn);
    }

    private static bool Dismissible(Page page) => page.Phase == PagePhase.Live && page.Engine.Supports(EngineCapability.BeforeUnload);

    #endregion

    #region Actions - Engines

    /// Moving engines discards the old document. Its normal before-unload
    /// decision must finish first, and a canceled or stale move changes no
    /// site preference. A page that moved, closed or lost access while the
    /// question was open never moves from this answer.
    internal void Move(Page page, Engine engine, string? address, RehostReason reason, bool remembersSite, CoreTurn turn,
        AddressResolution? fallback = null) {
        var previous = page.Engine;
        long document = page.Documents;
        var origin = address is null ? null : new WebAddress(address).Origin;
        var siteEngine = origin is null ? null : device.ChosenEngine(page.SpaceId, origin);
        Start(turn.Ids.Next(), quits: false, [page.Id], turn, (allowed, answering) => {
            if (!allowed || !ReferenceEquals(pages.Hosted(page.Id), page) || !ReferenceEquals(page.Engine, previous)
                || page.Documents != document || pages.Shown(page) is null)
                return;
            if (remembersSite && origin is not null) {
                if (device.ChosenEngine(page.SpaceId, origin) != siteEngine) return;
                device.Choose(page.SpaceId, origin, engine.Kind);
            }
            pages.Rehost(page, engine, address, reason, answering);
            if (fallback is not null) page.FallBackToHttp(fallback);
        });
    }

    /// Going back or forward to an entry another engine held discards the
    /// document the page shows, as a move does, so its before-unload decision
    /// finishes first. A canceled answer leaves the page where it is, and a
    /// page that moved, closed or showed another document while the question
    /// was open does not go.
    internal void Return(Page page, Guid entryId, CoreTurn turn) {
        var previous = page.Engine;
        long document = page.Documents;
        Start(turn.Ids.Next(), quits: false, [page.Id], turn, (allowed, answering) => {
            if (!allowed || !ReferenceEquals(pages.Hosted(page.Id), page) || !ReferenceEquals(page.Engine, previous)
                || page.Documents != document || pages.Shown(page) is null)
                return;
            pages.Return(page, entryId, answering);
        });
    }

    /// Going back past the first page of a tab another tab opened closes the
    /// tab and discards its document, so its before-unload decision finishes
    /// first, as the tab's close button asks it. A canceled answer leaves the
    /// tab open, and a page that moved, closed, showed another document, gained
    /// an entry to go back to, or lost the tab that opened it, as its tab saved
    /// or pinned does, while the question was open does not close; one that
    /// did not, closes what owns it, returning its window to `returningTo`.
    internal void CloseOwner(Page page, Guid returningTo, CoreTurn turn) {
        var previous = page.Engine;
        long document = page.Documents;
        var owner = (page.WorkspaceId, page.SpaceId, page.TabId, page.WindowId);
        Start(turn.Ids.Next(), quits: false, [page.Id], turn, (allowed, answering) => {
            if (!allowed || !ReferenceEquals(pages.Hosted(page.Id), page) || !ReferenceEquals(page.Engine, previous)
                || page.Documents != document || (page.WorkspaceId, page.SpaceId, page.TabId, page.WindowId) != owner
                || page.OpenerTabId != returningTo || page.History.CanGoBack || pages.Shown(page) is null)
                return;
            pages.CloseOwner(page, answering, returningTo);
        });
    }

    #endregion

    #region Actions - Reports

    /// The page the preparation waits for went, so it has nothing to answer.
    public void Prune(CoreTurn turn) {
        if (underway?.Awaiting is not { } pageId || Asking(pageId) is not null) return;
        underway.Awaiting = null;
        underway.Asked.Remove(pageId);
        Advance(turn);
    }

    /// A renderer that stopped cannot answer for its old document. Abort the
    /// close so an automatic recovery cannot make that document's choice.
    internal void PageStopped(Guid pageId, CoreTurn turn) {
        if (underway?.Awaiting == pageId) Finish(allowed: false, turn);
    }

    /// The page `pageId` names asks before it goes. The window that shows the
    /// question comes to the front, since the person may be closing another
    /// one, with this one behind it or minimized. Only a close the person
    /// asked for does this: a tab or an engine move asks where it is. Answers
    /// whether a window came forward.
    internal bool ShowQuestion(Guid pageId, CoreTurn turn) {
        if (!device.Platform.Prompts.AnswersOnlyThroughWindows || underway is not { Completion: null, Canceled: false }
            || underway.Awaiting != pageId || pages.Hosted(pageId) is not { } page)
            return false;
        // A question the window can't list yet waits for the person in its page's Space.
        if (page.QuickWindowFrameId is null && device.OpenWindow(page.WindowId) is not null && pages.Shown(page) is null)
            new ShowSpace(page.WindowId, page.SpaceId).Apply(device, turn);
        turn.Changes.Publish(new WindowBroughtForward(page.NativeWindowId));
        return true;
    }

    #endregion

    #region Actions - Downloads

    /// Where only windows answer, the window that quits comes to the front with
    /// its question about the downloads in progress, since it may be behind the
    /// window whose page asked before it, or the one the person closes now.
    /// Answers whether it came forward: a quit no open window asked for has none.
    private bool ShowDownloadsQuestion(CoreTurn turn) {
        if (!device.Platform.Prompts.AnswersOnlyThroughWindows || underway is not { PromptId: not null } preparation
            || device.OpenWindow(preparation.RequestId) is null)
            return false;
        turn.Changes.Publish(new WindowBroughtForward(preparation.RequestId));
        return true;
    }

    /// The question about downloads in progress, while a quit waits for it: a
    /// warning whose default, Keep Browsing, also answers Escape.
    internal IEnumerable<WaitingQuestion> Asked() {
        if (QuitPromptId is not { } promptId) yield break;
        PromptAction Button(PromptLabel title, bool quits) => new(title.Plain(), AccessibilityTitle: null, IsDestructive: false,
            IsDefault: !quits, AnswersEscape: !quits, new PromptCommitMove(new AnswerQuitWithDownloads(promptId, quits)));
        yield return new(promptId, PageId: null, WindowId: null, new ButtonPrompt(new(
            PromptLabel.QuitWithDownloadsQuestion.WithCount(downloads.LiveCount), Paragraphs: [],
            [Button(PromptLabel.KeepBrowsing, quits: false), Button(PromptLabel.Quit, quits: true)], Warns: true)), ComesForward: true);
    }

    /// The person chose to quit and stop the downloads in progress. Each is
    /// stopped on its engine, and the quit goes once none is live, as the
    /// engines report them stopped: an engine handed the quit while one of
    /// its downloads still runs would ask about it again on its own. An
    /// engine that has not reported by `DownloadStopLimit` holds the quit no
    /// longer.
    internal void StopDownloads(CoreTurn turn) {
        var preparation = underway!;
        if (preparation.PromptId is { } prompt) turn.Changes.Publish(new PromptSettled(prompt));
        preparation.PromptId = null;
        preparation.StopsDownloads = true;
        engineDownloads.StopAll(turn);
        DownloadsChanged(turn);
        if (ReferenceEquals(underway, preparation))
            preparation.StopLimit = turn.App.After(DownloadStopLimit, elapsed => StopWaiting(preparation, elapsed));
    }

    /// The engines did not report every download the quit stopped in time:
    /// the quit goes anyway, unless it went already.
    private void StopWaiting(Preparation preparation, CoreTurn turn) {
        if (ReferenceEquals(underway, preparation)) Finish(allowed: true, turn);
    }

    /// The downloads changed. A quit that waits on them goes once none is
    /// live and no engine asked to cancel one still runs it: one stopping
    /// them as the last stops, and one still asking the person as the last
    /// ends, since the question has nothing left to ask. A download the
    /// person cancels meanwhile ends at once, but still holds the quit until
    /// its engine reports it stopped.
    internal void DownloadsChanged(CoreTurn turn) {
        if (underway is not { Quits: true } preparation || (preparation.PromptId is null && !preparation.StopsDownloads)
            || downloads.LiveCount > 0 || engineDownloads.AnyStopping)
            return;
        Finish(allowed: true, turn);
    }

    #endregion

    #region Actions - Rules

    /// Asks the next page that may still ask, or finishes: not allowed when a
    /// page that agreed shows another document since, unless the close asks it
    /// again, and for a quit with downloads in progress, once the person
    /// answers.
    internal void Advance(CoreTurn turn) {
        var preparation = underway!;
        if (preparation.Canceled) {
            Finish(allowed: false, turn);
            return;
        }
        do {
            while (preparation.Pending.TryDequeue(out var pageId)) {
                if (Asking(pageId) is not { } page) continue;
                preparation.Awaiting = page.Id;
                preparation.Asked[page.Id] = page.Documents;
                if (device.Platform.Prompts.AnswersOnlyThroughWindows && prompts.HasBeforeUnload(page.Id)) {
                    turn.Changes.Publish(new ClosePageAsked(page.Id));
                    ShowQuestion(page.Id, turn);
                }
                turn.Issue(page.Engine, new CheckBeforeUnload(page.Id));
                return;
            }
            if (preparation.AsksAgain)
                foreach (var pageId in Unanswered(preparation) ?? []) preparation.Pending.Enqueue(pageId);
        } while (preparation.Pending.Count > 0);
        if (!StillAgreed(preparation)) {
            Finish(allowed: false, turn);
            return;
        }
        int live = downloads.LiveCount;
        if (preparation.Quits && live > 0) {
            preparation.PromptId = turn.Ids.Next();
            turn.Changes.Publish(new QuitWithDownloadsAsked(preparation.PromptId.Value, preparation.RequestId, live));
            ShowDownloadsQuestion(turn);
            return;
        }
        Finish(allowed: true, turn);
    }

    internal void Finish(bool allowed, CoreTurn turn) {
        var preparation = underway!;
        underway = null;
        preparation.StopLimit?.Dispose();
        allowed = allowed && StillAgreed(preparation);
        if (preparation.Quits && allowed) device.AcceptQuit();
        if (preparation.PromptId is { } prompt) turn.Changes.Publish(new PromptSettled(prompt));
        if (preparation.Completion is { } completion) completion(allowed, turn);
        else if (!preparation.Canceled) turn.Changes.Publish(new CloseReady(preparation.RequestId, allowed));
    }

    private bool StillAgreed(Preparation preparation) => Unanswered(preparation) is { Count: 0 };

    /// The pages the close covers now that have not agreed as they stand, in
    /// order, or null once what was asked for no longer stands: a page that
    /// agreed to go would stay open, as a Peek kept as a tab of its own does.
    private List<Guid>? Unanswered(Preparation preparation) {
        if (preparation.Reach() is not { } reached
            || preparation.Asked.Keys.Any(pageId => !reached.Contains(pageId) && Asking(pageId) is not null)) return null;
        return [.. reached.Where(pageId => Asking(pageId) is { } page
            && !(preparation.Asked.TryGetValue(pageId, out long document) && document == page.Documents))];
    }

    /// A live page, which its engine can ask.
    private Page? Asking(Guid pageId) => pages.Hosted(pageId) is { } page && page.Phase == PagePhase.Live ? page : null;

    #endregion
}
