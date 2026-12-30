using CrestCore.Contracts;

namespace CrestCore.Application;

public sealed partial class NativeSessionAuthority {
    #region Types

    /// What a clear of a Space's open tabs took, or a close of the tabs and
    /// folders selected in it, which taking it back puts back: the Space as it
    /// stood before the clear `Id`, the tabs the clear archived from it, the
    /// folders selected with them, and the tab the window that asked goes back
    /// to, or null when it stays on the one it shows. Once taken back, it also
    /// knows the identity each saved tab and folder it took was remade with.
    internal sealed record ClearMark(Guid Id, SpaceState Before, IReadOnlySet<Guid> TabIds, IReadOnlySet<Guid> FolderIds, Guid? Shown,
        IReadOnlyDictionary<Guid, Guid>? Remade = null);

    #endregion

    #region Static Variables

    /// The most clears a workspace remembers, the latest ones kept.
    internal const int RememberedClears = 20;

    #endregion

    #region Variables

    /// The clears this workspace made, latest last. Kept in memory only, as
    /// the undo that takes one back is.
    private readonly List<ClearMark> clears = [];

    #endregion

    #region Actions - Clearing

    /// The clear `id` names while the workspace remembers it, or null. The
    /// caller holds the gate.
    internal ClearMark? RememberedClear(Guid id) => clears.FirstOrDefault(mark => mark.Id == id);

    /// The identity the tab or folder that was `id` before a clear has now:
    /// a later one, once taken back, may have remade it. The caller holds the
    /// gate.
    internal Guid PresentIdentity(Guid id) =>
        clears.Aggregate(id, (present, mark) => mark.Remade is { } remade && remade.TryGetValue(present, out var made) ? made : present);

    /// Remembers `mark`, a clear whose state just committed, as the latest
    /// clear, forgetting the oldest past the limit. The caller holds the gate.
    private void Remember(ClearMark mark) {
        clears.RemoveAll(remembered => remembered.Id == mark.Id);
        clears.Add(mark);
        if (clears.Count > RememberedClears) clears.RemoveAt(0);
    }

    #endregion
}
