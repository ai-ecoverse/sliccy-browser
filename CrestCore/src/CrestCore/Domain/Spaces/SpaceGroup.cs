using CrestCore.Contracts;

namespace CrestCore.Domain;

/// A primary Space and the Sub-Spaces that joined its session, in order. Every member
/// browses with the primary's profile, and they sit together: the primary, then its
/// Sub-Spaces. A Space on its own is a group of one, and no two groups browse with one
/// profile; see <see cref="SpaceGroups"/>.
internal sealed record SpaceGroup(SpaceState Primary, IReadOnlyList<SpaceState> SubSpaces) {
    #region Variables

    /// Collections are owned when constructed or replaced on a copy.
    public IReadOnlyList<SpaceState> SubSpaces {
        get;
        init => field = [.. value];
    } = [.. SubSpaces];

    /// The primary, then its Sub-Spaces.
    public IReadOnlyList<SpaceState> Members => [Primary, .. SubSpaces];

    /// The profile every member browses with.
    public Guid ProfileId => Primary.ProfileId;

    /// The member a person used last: the one whose tab was shown most recently.
    public SpaceState LastUsed => Members.MaxBy(member => member.LastShownAt)!;

    #endregion

    #region Actions - Reading

    /// The group as its workspace publishes it. No Space of a private one
    /// may join another.
    internal SpaceGroupState Published(bool isPrivate) =>
        new(Primary.Id, [.. Members.Select(member => new SpaceGroupMember(member.Id, !isPrivate && MayJoinAnother(member)))]);

    #endregion

    #region Actions - Rules

    /// Whether `member` may become a Sub-Space of another group: a Sub-Space,
    /// or a Space on its own that browses with its own profile. A primary owns
    /// the session its Sub-Spaces share, or one it took over.
    internal bool MayJoinAnother(SpaceState member) =>
        member.PrimaryId is not null || SubSpaces.Count == 0 && member.ProfileId == member.OwnProfileId;

    #endregion

    #region Actions - Questions

    /// What separating `space`, a Sub-Space of this group, asks the person and
    /// commits once confirmed. Null when `space` is not a Sub-Space of this
    /// group.
    internal ConfirmSeparateSpace? SeparationQuestion(Guid workspaceId, SpaceState space) {
        if (space.PrimaryId != Primary.Id) return null;
        string name = space.Settings.Name;
        var question = new SettingsConfirmedCommit(
            SpaceQuestionLabel.SeparateTitle.WithPair(name, Primary.Settings.Name),
            SpaceQuestionLabel.SeparateMessage.WithName(name),
            SpaceQuestionLabel.SeparateConfirm.Plain(),
            IsDestructive: false,
            new SeparateSpace(workspaceId, space.Id));
        return new(space.Id, [space.Id], question);
    }

    /// What joining `space` into this group asks the person and commits once
    /// confirmed.
    internal ConfirmJoinSpaceGroup JoinQuestion(Guid workspaceId, SpaceState space) {
        string name = space.Settings.Name;
        string targetName = Primary.Settings.Name;
        var question = new SettingsConfirmedCommit(
            SpaceQuestionLabel.JoinTitle.WithPair(name, targetName),
            SpaceQuestionLabel.JoinMessage.WithPair(name, targetName),
            SpaceQuestionLabel.JoinConfirm.Plain(),
            IsDestructive: false,
            new JoinSpace(workspaceId, space.Id, Primary.Id));
        return new(space.Id, Primary.Id, [space.Id, Primary.Id], question, SpaceQuestionLabel.GroupUpdateNotice.Plain());
    }

    /// What deleting `space`, a member of this group, asks the person and
    /// commits once confirmed.
    internal ConfirmDeleteSpace DeletionQuestion(Guid workspaceId, Guid windowId, SpaceState space, Guid operationId) {
        string name = space.Settings.Name;
        if (space.PrimaryId is not null) {
            var subSpaceQuestion = new SettingsConfirmedCommit(
                SpaceQuestionLabel.DeleteSpaceTitle.WithName(name),
                SpaceQuestionLabel.DeleteSubSpaceMessage.WithName(Primary.Settings.Name),
                SpaceQuestionLabel.DeleteSubSpaceConfirm.Plain(),
                IsDestructive: true,
                new BeginDeletingSpace(workspaceId, windowId, space.Id, operationId));
            return new(space.Id, [], subSpaceQuestion, []);
        }
        if (SubSpaces.Count == 0) {
            var standaloneQuestion = new SettingsConfirmedCommit(
                SpaceQuestionLabel.DeleteSpaceTitle.WithName(name),
                SpaceQuestionLabel.DeleteStandaloneMessage.Plain(),
                SpaceQuestionLabel.DeleteStandaloneConfirm.Plain(),
                IsDestructive: true,
                new BeginDeletingSpace(workspaceId, windowId, space.Id, operationId));
            return new(space.Id, [], standaloneQuestion, []);
        }
        IReadOnlyList<SpaceDeletionSuccessor> successors = [.. SubSpaces.Select(subSpace => new SpaceDeletionSuccessor(
            subSpace.Id,
            subSpace.Settings.Name,
            new BeginDeletingSpace(workspaceId, windowId, space.Id, operationId, subSpace.Id)))];
        var primaryQuestion = new SettingsConfirmedCommit(
            SpaceQuestionLabel.DeleteSpaceTitle.WithName(name),
            SpaceQuestionLabel.DeletePrimaryMessage.WithName(name),
            SpaceQuestionLabel.DeletePrimaryConfirm.WithName(name),
            IsDestructive: true,
            successors[0].Intent);
        return new(space.Id, [space.Id], primaryQuestion, successors);
    }

    /// What deleting this primary together with its staying Sub-Spaces asks
    /// the person and commits once confirmed. Null when this group has no
    /// staying Sub-Spaces.
    internal ConfirmDeleteSpaceWithSubSpaces? GroupDeletionQuestion(Guid workspaceId, Guid windowId) {
        if (SubSpaces.Count == 0) return null;
        var question = new SettingsConfirmedCommit(
            SpaceQuestionLabel.DeleteGroupTitle.WithCount(Primary.Settings.Name, SubSpaces.Count),
            SpaceQuestionLabel.DeleteGroupMessage.Plain(),
            SpaceQuestionLabel.DeleteGroupConfirm.Plain(),
            IsDestructive: true,
            new BeginDeletingSpaceGroup(workspaceId, windowId, Primary.Id));
        return new(Primary.Id, question);
    }

    #endregion

    #region Actions - Succession

    /// The group's members once `successor`, one of its Sub-Spaces, takes the
    /// group over at `now` from its primary, whose deletion begins: the
    /// successor leads the group with its session, every other Sub-Space joins
    /// it, and what the primary kept for the group moves to it. The primary's
    /// history is made again there, since a history record never changes
    /// Space, merged with the successor's own, newest first and up to the most
    /// a history keeps; each entry made again takes an identity drawn from the
    /// successor's and its own, so every device that hands the group over
    /// makes the same records. While the group shares pinned tabs, the
    /// primary's pins move there ahead of the successor's own, up to the most a
    /// Space pins, and the rest become its saved tabs.
    internal IReadOnlyList<SpaceState> HandedTo(SpaceState successor, DateTimeOffset now) {
        var primary = Primary;
        var leading = successor with {
            Membership = SpaceMembership.Leading(ProfileId, now),
            History = Merged(primary.History, successor.History, entry => Derived(successor.Id, entry.Id))
        };
        if (!primary.Settings.SeparatesPinnedTabs) {
            List<TabState> pins = [.. primary.Tabs.Where(tab => tab.IsPinned), .. successor.Tabs.Where(tab => tab.IsPinned)];
            leading = leading with {
                Tabs = [.. pins.Take(TabPlacement.PinnedCapacity),
                    .. pins.Skip(TabPlacement.PinnedCapacity).Select(tab => tab with { Placement = TabPlacement.Pinned.OverflowsTo! }),
                    .. successor.Tabs.Where(tab => !tab.IsPinned)]
            };
            primary = primary with { Tabs = [.. primary.Tabs.Where(tab => !tab.IsPinned)] };
        }
        return [primary, leading, .. SubSpaces.Where(member => member.Id != successor.Id)
            .Select(member => member with { Membership = SpaceMembership.Joining(leading, now) })];
    }

    /// `kept` with the entries of `moved` made again in it, one entry per
    /// address, newest first and up to the most a history keeps: an address
    /// both hold keeps `kept`'s identity with the visits of both.
    private static IReadOnlyList<HistoryEntryState> Merged(IReadOnlyList<HistoryEntryState> moved, IReadOnlyList<HistoryEntryState> kept,
        Func<HistoryEntryState, Guid> identity) {
        var byUrl = kept.DistinctBy(entry => entry.Url).ToDictionary(entry => entry.Url);
        foreach (var entry in moved) {
            byUrl[entry.Url] = byUrl.TryGetValue(entry.Url, out var existing)
                ? existing with {
                    Title = entry.LastVisitedAt > existing.LastVisitedAt ? entry.Title : existing.Title,
                    FirstVisitedAt = entry.FirstVisitedAt < existing.FirstVisitedAt ? entry.FirstVisitedAt : existing.FirstVisitedAt,
                    LastVisitedAt = entry.LastVisitedAt > existing.LastVisitedAt ? entry.LastVisitedAt : existing.LastVisitedAt,
                    VisitCount = existing.VisitCount + entry.VisitCount
                }
                : entry with { Id = identity(entry) };
        }
        return [.. byUrl.Values.OrderByDescending(entry => entry.LastVisitedAt).Take(HistoryEntryState.MaximumEntries)];
    }

    /// The identity `space` gives what it makes again of `source`: the same
    /// on every device, and unlike any other.
    private static Guid Derived(Guid space, Guid source) {
        Span<byte> input = stackalloc byte[32];
        space.TryWriteBytes(input[..16]);
        source.TryWriteBytes(input[16..]);
        Span<byte> hash = stackalloc byte[32];
        System.Security.Cryptography.SHA256.HashData(input, hash);
        // A version 8 identity, of the RFC 4122 variant.
        hash[7] = (byte)((hash[7] & 0x0F) | 0x80);
        hash[8] = (byte)((hash[8] & 0x3F) | 0x80);
        return new Guid(hash[..16]);
    }

    #endregion
}
