using CrestCore.Contracts;

namespace CrestCore.Domain;

/// What a device's shortcut choices are read over: the commands it shows
/// anywhere, in order, the only ones that can hold or lose a chord; the
/// platform whose default keys they take; and which way its interface reads.
public sealed record ShortcutCatalog(IReadOnlyList<BrowserCommand> Offered, DevicePlatform Platform, InterfaceLayoutDirection Direction) {
    #region Actions - Default keys

    /// The chord Crest gives `command` here, if any.
    internal ShortcutChord? Default(BrowserCommand command) =>
        command.DefaultShortcut(Platform) is { } fallback ? Facing(command, fallback) : null;

    /// The other chords Crest gives `command` here.
    internal IEnumerable<ShortcutChord> Alternates(BrowserCommand command) =>
        command.AlternateShortcuts.Where(alternate => alternate.Platform == Platform).Select(alternate => Facing(command, alternate));

    /// The chord of `shortcut`, one of `command`'s. The catalog writes keys
    /// for an interface that reads left to right. One that reads right to left
    /// has the next Space or card on the left, so there ← and → change places
    /// and each still goes the way it points. A command that names a side of
    /// the screen keeps the arrow to it.
    private ShortcutChord Facing(BrowserCommand command, ShortcutDefault shortcut) {
        var chord = ShortcutChord.Of(shortcut.Keys);
        return Direction.TurnsArrows && !command.NamesSide ? chord.Turned : chord;
    }

    #endregion

    #region Actions - Drawing

    /// `chord` as the platform shows it, or no keys for none.
    internal IReadOnlyList<KeyCap> Caps(ShortcutChord? chord) => chord is null ? [] : KeyCap.Of(chord.Keys, Platform);

    #endregion
}
