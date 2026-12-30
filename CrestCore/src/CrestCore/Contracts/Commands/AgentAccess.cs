namespace CrestCore.Contracts;

/// Whether an agent the person approved may run a command. Every command names
/// one, with no default, so a new command doesn't build until someone decides.
/// It says nothing of where an agent reaches: a locked Space, a private window
/// and a tab it may not use stay out of its reach whatever a command says.
internal sealed class AgentAccess {
    #region Static Variables

    /// Only the person runs it: it shows Crest's own interface, changes what
    /// the person looks at, or hands something out of Crest.
    internal static readonly AgentAccess NotOffered = new(isOffered: false, asksEachTime: false);

    /// An agent runs it without asking again: it does no more than the agent
    /// may already do to a tab, or the person can take it back.
    internal static readonly AgentAccess Offered = new(isOffered: true, asksEachTime: false);

    /// An agent may ask for it, and the person agrees every time: it opens a
    /// window, or erases or closes more than the agent's own tab.
    internal static readonly AgentAccess AsksEachTime = new(isOffered: true, asksEachTime: true);

    #endregion

    #region Variables

    /// Whether an agent can ask for the command at all.
    internal bool IsOffered { get; }

    /// Whether the person agrees each time before it runs.
    internal bool AsksPerson { get; }

    #endregion

    #region Constructors

    private AgentAccess(bool isOffered, bool asksEachTime) {
        IsOffered = isOffered;
        AsksPerson = asksEachTime;
    }

    #endregion
}
