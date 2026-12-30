using System.Globalization;
using System.Text;

namespace CrestCore.Contracts;

#region Types

/// Who an agent is, as macOS verified the program that runs it: a signed
/// program by its team and signing identifier, any other by its path.
/// `Client` is the name the agent gave, which counts only for a general
/// interpreter such as node or python, since every agent it runs shares its
/// signature.
public sealed record AgentIdentity(string? TeamId, string? SigningId, string? Path, string? Client) {
    #region Static Variables

    public const int MaximumField = 255;
    public const int MaximumPath = 1024;

    #endregion

    #region Actions - Rules

    /// The identity with the name its agent gave cleaned as Crest shows names,
    /// which is how the device keeps and compares it.
    internal AgentIdentity Normalized() => this with { Client = AgentPreferences.CleanName(Client) };

    /// Whether the identity names a program: a team and signing identifier,
    /// or an absolute path, each within its bounds.
    internal bool IsValid {
        get {
            bool signed = !string.IsNullOrWhiteSpace(TeamId) && !string.IsNullOrWhiteSpace(SigningId) && Path is null
                && TeamId.Length <= MaximumField && SigningId.Length <= MaximumField;
            bool located = TeamId is null && SigningId is null && Path is { Length: > 1 and <= MaximumPath } path
                && path.StartsWith('/');
            return (signed || located) && Client is null or { Length: > 0 and <= AgentPreferences.MaximumName };
        }
    }

    #endregion
}

/// An agent the person allowed, and the name Crest shows it by.
public sealed record ApprovedAgent(AgentIdentity Identity, string Name);

/// A tool a site's pages offer through WebMCP that the person let their
/// automations, such as shortcuts, run on that site without asking again:
/// the site's origin and the name its pages register the tool under.
public sealed record AutomationTool(SiteOrigin Origin, string Name) {
    #region Static Variables

    /// The longest name WebMCP lets a page register a tool under.
    public const int MaximumName = 128;

    #endregion

    #region Actions - Rules

    /// Whether the tool is one a page may offer: a secure web origin, and a
    /// name WebMCP accepts, of letters, digits, `_`, `.` and `-`.
    internal bool IsValid => Origin.IsValid && Origin.IsSecureContext && Name.Length is > 0 and <= MaximumName
        && Name.All(character => char.IsAsciiLetterOrDigit(character) || character is '_' or '.' or '-');

    #endregion
}

#endregion

/// Whether agents, such as coding agents and scripts the person runs, may use
/// Crest on this Mac; whether they may run scripts in a page's own world; the
/// Spaces of the person's own session they may reach; the agents the person
/// allowed; and the page tools they let automations run without asking,
/// least recently allowed first. The device store keeps them and never syncs
/// them. Each edit answers the revised preferences, or throws the rule that
/// refuses it.
public sealed record AgentPreferences(bool IsOn, bool RunsScripts, IReadOnlyList<Guid> SpaceIds,
    IReadOnlyList<ApprovedAgent> Agents, IReadOnlyList<AutomationTool> AutomationTools) {
    #region Static Variables

    /// The preferences of a device that never chose any: off, reaching no
    /// Space, trusting no agent and letting automations run no tool unasked.
    internal static AgentPreferences Off { get; } = new(IsOn: false, RunsScripts: false, [], [], []);

    public const int MaximumAgents = 32;
    public const int MaximumName = 64;
    /// The most page tools automations run unasked; past it, the one allowed
    /// longest ago is asked about again.
    public const int MaximumAutomationTools = 256;

    #endregion

    #region Actions - Spaces

    /// Allows or stops allowing agents to reach `spaceId`. An allowed Space
    /// keeps its place, and a newly allowed one goes after the others.
    public AgentPreferences Allowing(Guid spaceId, bool allowed) {
        var others = SpaceIds.Where(candidate => candidate != spaceId);
        if (!allowed) return this with { SpaceIds = [.. others] };
        return SpaceIds.Contains(spaceId) ? this : this with { SpaceIds = [.. others, spaceId] };
    }

    /// A deleted Space is no longer one agents may reach.
    public AgentPreferences Forgetting(Guid spaceId) => Allowing(spaceId, allowed: false);

    #endregion

    #region Actions - Agents

    /// Whether the person allowed the agent `identity` names.
    public bool Approves(AgentIdentity identity) {
        ArgumentNullException.ThrowIfNull(identity);
        var normalized = identity.Normalized();
        return Agents.Any(agent => agent.Identity == normalized);
    }

    /// Trusts `agent` from now on, under its cleaned name. An agent approved
    /// before keeps its place and takes the new name. Refused with
    /// `InvalidAgent` for an identity that names no program or a name with
    /// nothing to show, and with `AgentsFull` past `MaximumAgents`.
    public AgentPreferences Approving(ApprovedAgent agent) {
        ArgumentNullException.ThrowIfNull(agent);
        var identity = agent.Identity.Normalized();
        if (!identity.IsValid || CleanName(agent.Name) is not { } name) throw new Rejected(new InvalidAgent(MaximumName));
        var approved = new ApprovedAgent(identity, name);
        if (Agents.Any(candidate => candidate.Identity == identity))
            return this with { Agents = [.. Agents.Select(candidate => candidate.Identity == identity ? approved : candidate)] };
        if (Agents.Count >= MaximumAgents) throw new Rejected(new AgentsFull(MaximumAgents));
        return this with { Agents = [.. Agents, approved] };
    }

    /// Stops trusting the agent `identity` names; the next time it asks, the
    /// person is asked again.
    public AgentPreferences Forgetting(AgentIdentity identity) {
        ArgumentNullException.ThrowIfNull(identity);
        var normalized = identity.Normalized();
        return this with { Agents = [.. Agents.Where(candidate => candidate.Identity != normalized)] };
    }

    #endregion

    #region Actions - Automations

    /// Whether the person let automations run `tool` without asking.
    public bool Allows(AutomationTool tool) {
        ArgumentNullException.ThrowIfNull(tool);
        return AutomationTools.Contains(tool);
    }

    /// Lets automations run `tool` from now on without asking, as the most
    /// recently allowed. Past `MaximumAutomationTools`, the tool allowed
    /// longest ago goes. Refused with `InvalidAutomationTool` for a tool no
    /// page could offer.
    public AgentPreferences Allowing(AutomationTool tool) {
        ArgumentNullException.ThrowIfNull(tool);
        if (!tool.IsValid) throw new Rejected(new InvalidAutomationTool());
        var others = AutomationTools.Where(candidate => candidate != tool);
        return this with { AutomationTools = [.. others.TakeLast(MaximumAutomationTools - 1), tool] };
    }

    /// Asks again before automations next run `tool`.
    public AgentPreferences Forgetting(AutomationTool tool) {
        ArgumentNullException.ThrowIfNull(tool);
        return this with { AutomationTools = [.. AutomationTools.Where(candidate => candidate != tool)] };
    }

    #endregion

    #region Actions - Names

    /// `name` as Crest shows it: without control or formatting characters,
    /// such as the ones that reverse text, with runs of space as one, and at
    /// most `MaximumName` characters, never cut inside a character or left
    /// ending in a space; null when nothing is left to show. Cleaning a
    /// cleaned name leaves it as it is, so a stored name finds itself again.
    public static string? CleanName(string? name) {
        if (name is null) return null;
        var cleaned = new StringBuilder();
        bool spaced = false;
        foreach (var rune in name.EnumerateRunes()) {
            var category = Rune.GetUnicodeCategory(rune);
            if (category is UnicodeCategory.Control or UnicodeCategory.Format or UnicodeCategory.LineSeparator
                or UnicodeCategory.ParagraphSeparator or UnicodeCategory.Surrogate or UnicodeCategory.PrivateUse
                or UnicodeCategory.OtherNotAssigned || Rune.IsWhiteSpace(rune)) {
                spaced = cleaned.Length > 0;
                continue;
            }
            // A space is kept only with the character after it, and neither
            // is kept past the limit.
            int length = (spaced ? 1 : 0) + rune.Utf16SequenceLength;
            if (cleaned.Length + length > MaximumName) break;
            if (spaced) cleaned.Append(' ');
            spaced = false;
            cleaned.Append(rune.ToString());
        }
        return cleaned.Length == 0 ? null : cleaned.ToString();
    }

    #endregion

    #region Actions - Equality

    public bool Equals(AgentPreferences? other) => other is not null && IsOn == other.IsOn && RunsScripts == other.RunsScripts
        && SpaceIds.SequenceEqual(other.SpaceIds) && Agents.SequenceEqual(other.Agents)
        && AutomationTools.SequenceEqual(other.AutomationTools);

    public override int GetHashCode() => HashCode.Combine(IsOn, RunsScripts, SpaceIds.Count, Agents.Count, AutomationTools.Count);

    #endregion
}
