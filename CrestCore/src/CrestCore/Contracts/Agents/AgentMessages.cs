namespace CrestCore.Contracts;

#region Queries

/// What an agent's session may reach now. With agents off, or a session the
/// core does not know, there is no workspace and no Space. Otherwise
/// `WorkspaceId` is the person's own session, and `Spaces` lists each allowed
/// Space it holds that is not being deleted, in the session's order.
public sealed record AgentReachList(Guid? WorkspaceId, IReadOnlyList<AgentSpace> Spaces) {
    #region Actions - Equality

    public bool Equals(AgentReachList? other) =>
        other is not null && WorkspaceId == other.WorkspaceId && Spaces.SequenceEqual(other.Spaces);

    public override int GetHashCode() => HashCode.Combine(WorkspaceId, Spaces.Count);

    #endregion
}

/// A Space an agent may reach: its name, whether this process may show it,
/// and the tabs an agent may use in it, none while it is locked.
public sealed record AgentSpace(Guid SpaceId, string Name, bool IsLocked, IReadOnlyList<AgentTab> Tabs) {
    #region Actions - Equality

    public bool Equals(AgentSpace? other) => other is not null && SpaceId == other.SpaceId && Name == other.Name
        && IsLocked == other.IsLocked && Tabs.SequenceEqual(other.Tabs);

    public override int GetHashCode() => HashCode.Combine(SpaceId, Name, IsLocked, Tabs.Count);

    #endregion
}

/// A tab an agent may use: the name and address its Space shows, which section
/// it sits in, and whether the asking session already uses it. A tab showing
/// one of Crest's own views is never one.
public sealed record AgentTab(Guid TabId, string Title, string? Url, TabPlacement Placement, bool Claimed);

/// A command an agent may run on a tab: whether the person agrees each time
/// before it does, and why it would do nothing there now, or null while it can
/// run.
public sealed record AgentCommand(BrowserCommand Command, bool AsksPerson, Rejection? Obstacle);

/// The tabs automations, such as shortcuts, may use now, in the session's
/// order of Spaces and each Space's sidebar order.
public sealed record AutomationTabList(IReadOnlyList<AutomationTab> Tabs) {
    #region Actions - Equality

    public bool Equals(AutomationTabList? other) => other is not null && Tabs.SequenceEqual(other.Tabs);

    public override int GetHashCode() => Tabs.Count;

    #endregion
}

/// The Spaces of the person's own session automations may show, in the
/// session's order.
public sealed record AutomationSpaceList(IReadOnlyList<AutomationSpace> Spaces) {
    #region Actions - Equality

    public bool Equals(AutomationSpaceList? other) => other is not null && Spaces.SequenceEqual(other.Spaces);

    public override int GetHashCode() => Spaces.Count;

    #endregion
}

/// A Space automations may show: its name, and whether it is locked, which
/// keeps its tabs from them until the person unlocks it.
public sealed record AutomationSpace(Guid SpaceId, string Name, bool IsLocked);

/// A tab automations may use: the Space that shows it, the name and address
/// it shows, and which section it sits in.
public sealed record AutomationTab(Guid TabId, Guid SpaceId, string SpaceName, string Title, string? Url, TabPlacement Placement);

/// Whether an automation must ask the person before it runs `Tool`, the page
/// tool it named on the site its tab shows. An automation the person allows
/// keeps `Tool` with `AllowAutomationTool`, so it is not asked again.
public sealed record AutomationToolAccess(AutomationTool Tool, bool AsksFirst);

#endregion

#region Sessions

/// An agent connected now: who macOS says it is, the name and colour it goes
/// by, the tabs it uses, whether the person let it open windows without
/// asking each time, and what it did that changed the person's browser,
/// oldest first.
public sealed record AgentSessionState(Guid SessionId, AgentIdentity Identity, string Name, BrandColor? Color,
    IReadOnlyList<Guid> TabIds, bool OpensWindows, IReadOnlyList<AgentActivity> Activity) {
    #region Actions - Equality

    public bool Equals(AgentSessionState? other) => other is not null && SessionId == other.SessionId
        && Identity == other.Identity && Name == other.Name && Color == other.Color && TabIds.SequenceEqual(other.TabIds)
        && OpensWindows == other.OpensWindows && Activity.SequenceEqual(other.Activity);

    public override int GetHashCode() => HashCode.Combine(SessionId, Name, TabIds.Count);

    #endregion
}

/// One thing an agent did that changed the person's browser: what, what it
/// was about, such as an address or a tab's name, and when.
public sealed record AgentActivity(AgentActivityKind Kind, string Subject, DateTimeOffset At);

#endregion

#region Changes

/// This device's agent preferences changed.
public sealed record AgentPreferencesChanged(AgentPreferences Preferences) : Change;

/// The agents connected now, or the tabs they use, changed.
public sealed record AgentSessionsChanged(IReadOnlyList<AgentSessionState> Sessions) : Change {
    #region Actions - Equality

    public bool Equals(AgentSessionsChanged? other) => other is not null && Sessions.SequenceEqual(other.Sessions);

    public override int GetHashCode() => Sessions.Count;

    #endregion
}

#endregion

#region Rejections

/// This device offers no agents: only the Mac does.
public sealed record AgentsUnavailable : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Agents can’t use Crest on this device.";

    #endregion
}

/// The person has agents turned off.
public sealed record AgentsOff : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Agents are turned off in Crest’s settings.";

    #endregion
}

/// The person has not allowed this agent.
public sealed record AgentNotApproved : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The person hasn’t allowed this agent to use Crest.";

    #endregion
}

/// No agent is connected as `SessionId`.
public sealed record UnknownAgentSession(Guid SessionId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "This agent is no longer connected to Crest.";

    #endregion
}

/// Only a Space of the person's own session that they allow agents to reach
/// may be: never a private window's, a borrowed workspace's, or one being
/// deleted.
public sealed record AgentSpaceUnavailable(Guid SpaceId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "That Space isn’t one agents may use.";

    #endregion
}

/// The tab is not one an agent may use: it is in no Space the agent reaches,
/// shows one of Crest's own views, or sits in a locked Space.
public sealed record AgentTabUnavailable(Guid TabId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "That tab isn’t one agents may use.";

    #endregion
}

/// The person stopped this agent from using the tab.
public sealed record AgentTabStopped(Guid TabId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The person stopped agents from using this tab.";

    #endregion
}

/// `Command` is not one an agent may run on this device.
public sealed record AgentCommandUnavailable(BrowserCommand Command) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Agents can’t use that command.";

    #endregion
}

/// `Command` runs for an agent only once the person agrees to it.
public sealed record AgentCommandNeedsPerson(BrowserCommand Command) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "The person hasn’t agreed to this command.";

    #endregion
}

/// An agent's identity names no program, or its name has nothing to show
/// within `MaximumName` characters.
public sealed record InvalidAgent(int MaximumName) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Crest couldn’t tell which program this agent is.";

    #endregion
}

/// No agent more can be allowed: there are already `Maximum`.
public sealed record AgentsFull(int Maximum) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Too many agents are allowed. Forget one in Settings first.";

    #endregion
}

/// This device offers no automations: only the Mac, iPhone and iPad do.
public sealed record AutomationsUnavailable : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Shortcuts can’t use Crest on this device.";

    #endregion
}

/// The tab is not one automations may use: it is in no Space of the person's
/// own session, sits in a locked Space, or shows one of Crest's own views.
public sealed record AutomationTabUnavailable(Guid TabId) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "That tab isn’t one shortcuts can use.";

    #endregion
}

/// A page tool no web page could offer: its site isn't secure, or WebMCP
/// wouldn't take its name.
public sealed record InvalidAutomationTool : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "That page tool isn’t one shortcuts can use.";

    #endregion
}

/// No agent more can connect at once: there are already `Maximum`.
public sealed record AgentSessionsFull(int Maximum) : Rejection {
    #region Variables

    /// What the person is told.
    [Localized]
    public string Message => "Too many agents are using Crest right now.";

    #endregion
}

#endregion
