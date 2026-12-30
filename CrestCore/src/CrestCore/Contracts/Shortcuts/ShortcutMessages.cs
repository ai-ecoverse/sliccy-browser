namespace CrestCore.Contracts;

#region Queries

/// Who answers to a chord, which the platform shows as `Caps`: every command
/// that holds it, or the one it is a second chord of, and what the platform
/// keeps it for. Nobody does when `Commands` is empty and `Fixed` is null.
public sealed record ShortcutHolders(IReadOnlyList<KeyCap> Caps, IReadOnlyList<BrowserCommand> Commands, FixedShortcut? Fixed);

/// What a search of the shortcut settings found: commands, and keys the
/// platform keeps for itself.
public sealed record ShortcutMatches(IReadOnlyList<CommandMatch> Matches, IReadOnlyList<FixedShortcut> Fixed);

/// A command a search found, with the word it was found by where its title
/// does not show why, or null.
public sealed record CommandMatch(BrowserCommand Command, string? FoundBy);

/// Each numbered command that reaches something, in catalog order.
public sealed record NumberedSelectionList(IReadOnlyList<NumberedSelection> Selections);

#endregion

#region Changes

/// The keys each offered command answers to, or how they behave, changed.
/// `Bindings` covers every offered command, and the first that can run of
/// those holding the same keys answers them; the settings list keeps the order
/// of `BrowserCommand.All` instead. `Numbered` holds the numbered ones again,
/// as a row for each target rather than one for each number, and `Fixed` the
/// keys the platform keeps for itself. `IsCustomized` says whether the person
/// changed any shortcut, including one this device does not offer.
public sealed record ShortcutsChanged(IReadOnlyList<ShortcutBinding> Bindings, IReadOnlyList<NumberedShortcuts> Numbered,
    IReadOnlyList<FixedShortcutBinding> Fixed, bool IsCustomized) : Change;

/// Keys the platform keeps for itself, as it shows them: none while the
/// person gave them to `TakenBy`, a command.
public sealed record FixedShortcutBinding(FixedShortcut Shortcut, IReadOnlyList<KeyCap> Caps, BrowserCommand? TakenBy);

/// The keys one command answers to now, or null when it has none, as they are
/// and as the platform shows them; the other chords it answers to while it
/// holds its default ones, which it shows nowhere but the shortcut settings;
/// its default keys as the platform shows them, empty for none; the command
/// that answers to its default keys because the person gave them to it, which
/// leaves this one without any; whether anything here is the person's choice
/// rather than the default; who answers the keys while a focused page uses
/// them too, and whether a person may choose that; whether the keys are ones a
/// focused text field edits with, which the command then takes only when the
/// field has nothing to do with them; and whether holding them runs the
/// command again and again rather than once.
public sealed record ShortcutBinding(BrowserCommand Command, KeyCombination? Keys, IReadOnlyList<KeyCap> Caps,
    IReadOnlyList<ShortcutAlternate> Alternates, IReadOnlyList<KeyCap> DefaultCaps, BrowserCommand? DefaultTakenBy, bool IsCustomized,
    ShortcutPreference Preference, bool ChoosesPreference, bool YieldsToTextEditing, bool RepeatsWhileHeld) {
    #region Actions - Equality

    public bool Equals(ShortcutBinding? other) => other is not null && Command == other.Command && Keys == other.Keys
        && Caps.SequenceEqual(other.Caps) && Alternates.SequenceEqual(other.Alternates)
        && DefaultCaps.SequenceEqual(other.DefaultCaps) && DefaultTakenBy == other.DefaultTakenBy
        && IsCustomized == other.IsCustomized && Preference == other.Preference && ChoosesPreference == other.ChoosesPreference
        && YieldsToTextEditing == other.YieldsToTextEditing && RepeatsWhileHeld == other.RepeatsWhileHeld;

    public override int GetHashCode() => HashCode.Combine(Command, Keys, IsCustomized, Preference, RepeatsWhileHeld);

    #endregion
}

/// Another chord a command answers to beside the one it shows, such as ⌘= for
/// Zoom In's ⌘+: its keys, as they are and as the platform shows them.
public sealed record ShortcutAlternate(KeyCombination Keys, IReadOnlyList<KeyCap> Caps) {
    #region Actions - Equality

    public bool Equals(ShortcutAlternate? other) => other is not null && Keys == other.Keys && Caps.SequenceEqual(other.Caps);

    public override int GetHashCode() => Keys.GetHashCode();

    #endregion
}

/// The numbered commands of `Target` as one row: the modifiers they all hold
/// with their own digit, or null when they do not, those keys as the platform
/// shows them, with every digit as one, and their default ones likewise,
/// whether the numbers differ rather than all being without keys, and whether
/// any of them is the person's choice.
public sealed record NumberedShortcuts(NumberedSelectionTarget Target, ShortcutModifiers? Modifiers, IReadOnlyList<KeyCap> Caps,
    IReadOnlyList<KeyCap> DefaultCaps, bool Differs, bool IsCustomized);

#endregion

#region Rejections

/// The keys can never be a shortcut: they hold no supported modifier and are
/// not a function key, so a plain key would never reach the focused text
/// field, or they name no key.
public sealed record InvalidShortcut(KeyCombination Keys) : Rejection;

/// Other offered commands answer to the keys already, or none does and the
/// platform has them for `Fixed`, which gives way once the person agrees.
public sealed record ShortcutInUse(IReadOnlyList<BrowserCommand> Commands, FixedShortcut? Fixed) : Rejection;

/// The platform keeps the keys for `Shortcut`, so no command can have them.
public sealed record ShortcutIsFixed(FixedShortcut Shortcut) : Rejection;

#endregion

#region Models

/// A key and the modifiers held with it, as the shortcut catalog writes a
/// default. `Key` is the character the key types, or a special key's native
/// spelling, such as `leftArrow`, when `IsSpecialKey`.
public sealed record KeyCombination(string Key, bool IsSpecialKey, ShortcutModifiers Modifiers);

/// What a window's numbered commands choose from: the Space it shows, the tab
/// each stop of that Space's sidebar leads to, in order, and the Spaces it may
/// show, in order.
public sealed record NumberedChoices(Guid ShownSpaceId, IReadOnlyList<Guid> Tabs, IReadOnlyList<Guid> Spaces);

/// A numbered command, what it selects from, and where it leads: the Space
/// `SpaceId`, and for a tab the tab `TabId` the window shows there.
public sealed record NumberedSelection(BrowserCommand Command, NumberedSelectionTarget Target, Guid SpaceId, Guid? TabId);

/// A digit key of the keyboard layout in use: the symbol Shift types on it,
/// and the digit it types alone.
public sealed record ShiftedDigit(string Symbol, string Digit);

/// Keys Crest gives a command on one platform.
public sealed record ShortcutDefault(DevicePlatform Platform, KeyCombination Keys);

/// The modifier keys held with a shortcut's key. The values are the bits of
/// the native modifier mask that persisted shortcuts store. Command is the
/// platform's shortcut key: ⌘ on the Mac and iPad, Ctrl on Windows. Option is
/// ⌥ or Alt, and Control is the Mac's ⌃, which is the Windows key on Windows,
/// so no Windows default holds it.
[Flags]
public enum ShortcutModifiers {
    None = 0,
    Command = 1 << 0,
    Option = 1 << 1,
    Control = 1 << 2,
    Shift = 1 << 3
}

/// Where the shown tab's card stands in its split: the `Index` among the
/// `Count` cards the window shows side by side, one for a tab in no split.
public sealed record SplitRoom(int Index, int Count) {
    #region Actions - Room

    /// Whether the card has a slot `offset` cards along to move to.
    public bool HasRoom(int offset) => InterfaceLayoutDirection.CanStep(Index, Count, offset);

    #endregion
}

/// What a window shows, as the commands that act on it read it: the Space it
/// shows, in a private workspace or not, the tab it shows there, and what that
/// Space and tab allow. Commands carry their own needs over these facts; see
/// `CommandNeed`.
/// `SpaceId`: The Space shown, or null while the window shows none.
/// `TabCount`: How many tabs a number or a step reaches, a split as one.
/// `StepsToTab`: Whether a step from the shown tab reaches another.
/// `NumbersReachTab`: Whether some number shows a tab the window doesn't show
/// already.
/// `SpaceCount`: How many Spaces the window may show.
/// `HasRecentTab`: Whether the window has another recent tab to go to.
/// `ClearsOtherTabs`: Whether the Space lists an open tab, and holds one
/// beside those shown.
/// `ClearsTabs`: Whether the Space lists an open tab.
/// `SplitRoom`: Where the shown card stands in its split.
/// `HasPinnedRoom`: Whether the Space and the window's layout have room for
/// one more pinned tab, of the `PinnedCapacity` they hold.
public sealed record WindowCommandFacts(Guid? SpaceId, bool IsPrivate, TabState? ShownTab, bool HasArchivedTabs, int TabCount,
    bool StepsToTab, bool NumbersReachTab, int SpaceCount, bool HasRecentTab, bool ClearsOtherTabs, bool ClearsTabs, bool HasSplitCandidate,
    SplitRoom SplitRoom, bool HasOpenFolder, bool HasPinnedRoom, int PinnedCapacity) {
    #region Variables

    public bool ShowsSpace => SpaceId is not null;

    /// The Space shown, for a reason that names it.
    internal Guid ShownSpaceId => SpaceId ?? Guid.Empty;

    /// The tab shown, for a reason that names it.
    internal Guid ShownTabId => ShownTab?.Id ?? Guid.Empty;

    #endregion
}

#endregion
