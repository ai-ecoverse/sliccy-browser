using CrestCore.Contracts;

namespace CrestCore.Application;

/// The middle of a row a carry may land around: a tab's row, folding into a
/// new folder with it when `Folds`; one member's row of a split shown as rows,
/// the `MemberIndex`th of its `MemberCount`; or a split shown as one row,
/// named by its first tab `TabId`.
internal sealed record CarryTabDrop(CarryRowId Row, Guid TabId, int? MemberIndex, int MemberCount, bool Folds) {
    #region Variables

    /// Every part the row offers before the lift's drop targets decide:
    /// before the tab, folding with it where it folds, and after it.
    private IReadOnlyList<CarryTabPart> Candidates {
        get {
            int before = MemberIndex ?? 0;
            var split = MemberCount > 1 ? SidebarChromeLabel.DropJoinsSplit : SidebarChromeLabel.DropMakesSplit;
            CarryTabPart leading = new(TabId, MakesFolder: false, Index: before, Slots: MemberCount + 1, CarriedSlot: before, split);
            CarryTabPart trailing = new(TabId, MakesFolder: false, Index: MemberIndex + 1, Slots: MemberCount + 1,
                CarriedSlot: MemberIndex + 1 ?? MemberCount, split);
            CarryTabPart folder = new(TabId, MakesFolder: true, Index: null, Slots: 0, CarriedSlot: 0,
                SidebarChromeLabel.DropMakesFolder);
            return Folds ? [leading, folder, trailing] : [leading, trailing];
        }
    }

    #endregion

    #region Actions - Building

    /// The drops the rows `shown` offer: each tab's row in a section that
    /// holds splits, folding where a top list also holds folders; each member
    /// of a split shown as rows, top to bottom; and each split whose members
    /// stand side by side, as one row.
    internal static IEnumerable<(CarryTabDrop Drop, CarryRow Row)> In(IReadOnlyList<CarryRow> shown) {
        Dictionary<CarryRowId, List<CarryRow>> members = [];
        foreach (var row in shown) {
            if (row.Key.Kind != SidebarRowKind.Tab || row.Section.Tabs is not { HoldsSplits: true } placement) continue;
            if (row.Parent is { } parent) {
                if (!members.TryGetValue(parent, out var tabs)) members[parent] = tabs = [];
                tabs.Add(row);
            } else {
                yield return (Tab(row.Key.Id, folds: row.Section.ParentFolderId is null && placement.HoldsFolders), row);
            }
        }
        foreach (var (parent, tabs) in members) {
            if (!parent.Kind.GroupsTabs) continue;
            bool sideBySide = tabs.Any(tab => tabs.Any(other => other.Frame != tab.Frame
                && Math.Abs(other.Frame.MidY - tab.Frame.MidY) < tab.Frame.Height / 2));
            if (sideBySide) {
                if (shown.FirstOrDefault(row => row.Key == parent) is not { } split) continue;
                var first = tabs.MinBy(tab => tab.Frame.X)!;
                yield return (new(parent, first.Key.Id, MemberIndex: null, tabs.Count, Folds: false), split);
            } else {
                List<CarryRow> ordered = [.. tabs.OrderBy(tab => tab.Frame.Y)];
                for (int index = 0; index < ordered.Count; index++)
                    yield return (new(ordered[index].Key, ordered[index].Key.Id, index, ordered.Count, Folds: false), ordered[index]);
            }
        }
    }

    private static CarryTabDrop Tab(Guid tabId, bool folds) =>
        new(new CarryRowId(SidebarRowKind.Tab, tabId), tabId, MemberIndex: null, MemberCount: 1, folds);

    #endregion

    #region Actions - Parts

    /// The parts `targets` offers a lift, in order across the row.
    internal IReadOnlyList<CarryTabPart> Parts(DropTargetList targets) => [.. Candidates.Where(part => part.IsOfferedBy(targets))];

    /// The part of `count`, lying one after another along a line from
    /// `start` for `length`, the pointer at `at` along it lights: the one it
    /// stands level with, the nearer end's beyond them.
    internal static int PartAt(double at, double start, double length, int count) {
        if (count <= 1 || length <= 0) return 0;
        return (int)Math.Clamp(Math.Floor((at - start) / length * count), 0, count - 1);
    }

    #endregion
}
