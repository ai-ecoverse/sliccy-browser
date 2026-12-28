using CrestCore.Contracts;

namespace CrestCore.Domain;

public sealed partial class ShortcutOverrides {
    #region Actions - Numbers

    /// The numbered shortcuts of each target `catalog` holds commands for, as
    /// one row each.
    public IReadOnlyList<NumberedShortcuts> Numbered(ShortcutCatalog catalog) => [
        .. NumberedSelectionTarget.All.Where(target => Members(target, catalog).Count > 0)
            .Select(target => Numbered(target, catalog))
    ];

    private NumberedShortcuts Numbered(NumberedSelectionTarget target, ShortcutCatalog catalog) {
        var members = Members(target, catalog);
        var chords = members.Select(member => Effective(member, catalog)).ToList();
        var shared = Shared(members, chords);
        return new(target, shared, RangeCaps(members, shared, catalog),
            RangeCaps(members, Shared(members, [.. members.Select(catalog.Default)]), catalog),
            Differs: shared is null && chords.Exists(chord => chord is not null), members.Any(IsCustomizing));
    }

    /// The modifiers every one of `members` holds with its own digit in
    /// `chords`, or null when they do not.
    private static ShortcutModifiers? Shared(List<BrowserCommand> members, List<ShortcutChord?> chords) =>
        chords[0]?.Keys.Modifiers is { } modifiers
            && members.Zip(chords).All(pair => pair.Second == ShortcutChord.Of(pair.First.NumberKeys(modifiers))) ? modifiers : null;

    /// `modifiers` held with the digits of `members`, which show as one key.
    private static IReadOnlyList<KeyCap> RangeCaps(List<BrowserCommand> members, ShortcutModifiers? modifiers, ShortcutCatalog catalog) {
        if (modifiers is not { } held) return [];
        string range = $"{members[0].NumberKeys(ShortcutModifiers.None).Key}–{members[^1].NumberKeys(ShortcutModifiers.None).Key}";
        return KeyCap.Of(new(range, IsSpecialKey: false, held), catalog.Platform);
    }

    /// Every number of `target` held with `modifiers`. Throws `Rejected` with
    /// `ShortcutInUse` naming the other offered commands that answer to one of
    /// those chords, unless `takesKeys`, when they give them up.
    public ShortcutOverrides AssigningNumbers(NumberedSelectionTarget target, ShortcutModifiers modifiers, bool takesKeys,
        ShortcutCatalog catalog) {
        var chords = Members(target, catalog).ToDictionary(member => member, member => {
            var keys = member.NumberKeys(modifiers);
            return ShortcutChord.Usable(keys, catalog.Platform) ?? throw new Rejected(new InvalidShortcut(keys));
        });
        var revised = Releasing(target, chords.Values, takesKeys, catalog);
        foreach (var (member, chord) in chords) revised = revised.Setting(member, chord, catalog);
        return revised;
    }

    /// Every number of `target` answering to no chord.
    public ShortcutOverrides UnassigningNumbers(NumberedSelectionTarget target, ShortcutCatalog catalog) =>
        Members(target, catalog).Aggregate(this, (revised, member) => revised.Setting(member, null, catalog));

    /// Every number of `target` back on its defaults, taking those keys from
    /// other commands or refusing to as `AssigningNumbers` does.
    public ShortcutOverrides ResettingNumbers(NumberedSelectionTarget target, bool takesKeys, ShortcutCatalog catalog) {
        var members = Members(target, catalog);
        var revised = Releasing(target, members.Select(catalog.Default).OfType<ShortcutChord>(), takesKeys, catalog);
        return members.Aggregate(revised, (reset, member) => reset.Forgetting(member));
    }

    /// The choices once no offered command but `target`'s own answers to one
    /// of `chords`, which its holders give up only when `takesKeys`.
    private ShortcutOverrides Releasing(NumberedSelectionTarget target, IEnumerable<ShortcutChord> chords, bool takesKeys,
        ShortcutCatalog catalog) {
        var taken = chords.ToHashSet();
        IReadOnlyList<BrowserCommand> holders = [
            .. catalog.Offered.Where(other => other.Selects != target && Effective(other, catalog) is { } chord && taken.Contains(chord))
        ];
        if (holders.Count > 0 && !takesKeys) throw new Rejected(new ShortcutInUse(holders, Fixed: null));
        return holders.Aggregate(this, (revised, holder) => revised.Setting(holder, null, catalog));
    }

    private static List<BrowserCommand> Members(NumberedSelectionTarget target, ShortcutCatalog catalog) =>
        [.. catalog.Offered.Where(command => command.Selects == target).OrderBy(command => command.Number)];

    #endregion
}
