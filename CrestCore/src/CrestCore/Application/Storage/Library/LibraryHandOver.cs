namespace CrestCore.Application;

/// What an action the Spaces file decided still changes in another file. The
/// Spaces file keeps it, in the save that decided the action, until `File`
/// took it; `Number` is never used twice, so a file knows the ones it took.
internal sealed record LibraryHandOver(long Number, LibraryFile File, IReadOnlyList<LibraryEntry> Entries) {
    #region Actions - Taking

    /// `entries` for `file` to take at `number`, noting that it did.
    public static LibraryHandOver Making(long number, LibraryFile file, IReadOnlyList<LibraryEntry> entries) =>
        new(number, file, [.. entries, LibraryEntry.Only(LibraryEntryKind.TakenOver, [1], place: number)]);

    #endregion
}
