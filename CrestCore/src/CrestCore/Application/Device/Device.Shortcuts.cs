using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// This device's shortcut choices, which the device store keeps. What a
/// choice binds is read on the device's platform, over the commands its
/// default engine offers.
internal sealed partial class Device {
    #region Variables

    private ShortcutOverrides shortcuts = ShortcutOverrides.None;
    internal ShortcutOverrides ShortcutOverrides { get => shortcuts; set => shortcuts = value; }
    /// Which way the platform says its interface reads.
    private InterfaceLayoutDirection layoutDirection = InterfaceLayoutDirection.LeftToRight;

    #endregion

    #region Actions - Shortcut intents

    /// Runs one shortcut intent over the commands this device offers.
    public void Handle(ShortcutIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    /// Keeps the overrides `revise` makes of the device's own, and publishes
    /// the bindings over the offered commands when any of them changed.
    internal void ReviseShortcuts(CoreTurn turn, Func<ShortcutOverrides, ShortcutCatalog, ShortcutOverrides> revise) {
        lock (gate) {
            var revised = revise(shortcuts, ShortcutCatalog(turn.Offered));
            if (revised.SameAs(shortcuts)) return;
            var before = Shortcuts(turn.Offered);
            shortcuts = revised;
            storage?.EnqueueDevice(Records());
            PublishShortcuts(turn, before);
        }
    }

    /// Reads the default keys for an interface that reads `direction`, and
    /// publishes the bindings when that changed any of them.
    internal void ReadShortcuts(CoreTurn turn, InterfaceLayoutDirection direction) {
        lock (gate) {
            var before = Shortcuts(turn.Offered);
            layoutDirection = direction;
            PublishShortcuts(turn, before);
        }
    }

    /// Publishes the bindings when any differs from `before`. The caller holds
    /// the device lock.
    private void PublishShortcuts(CoreTurn turn, ShortcutsChanged before) {
        var after = Shortcuts(turn.Offered);
        if (after.IsCustomized != before.IsCustomized || !after.Bindings.SequenceEqual(before.Bindings)) turn.Changes.Publish(after);
    }

    /// What the choices are read over while this device offers `offered`. The
    /// caller holds the device lock.
    internal ShortcutCatalog ShortcutCatalog(IReadOnlyList<BrowserCommand> offered) => new(offered, platform, layoutDirection);

    /// The bindings over `offered` when the commands this device offers
    /// changed from `before`, or null when no binding differs.
    public ShortcutsChanged? ShortcutsAfter(IReadOnlyList<BrowserCommand> before, IReadOnlyList<BrowserCommand> offered) {
        lock (gate) {
            var previous = Shortcuts(before);
            var next = Shortcuts(offered);
            return next.Bindings.SequenceEqual(previous.Bindings) ? null : next;
        }
    }

    /// Every offered command's binding, in `offered` order: the first of two
    /// that hold the same keys runs, as when an earlier release stored one
    /// chord for both. The caller holds the device lock.
    internal ShortcutsChanged Shortcuts(IReadOnlyList<BrowserCommand> offered) {
        var catalog = ShortcutCatalog(offered);
        return new(shortcuts.Bindings(ShortcutCatalog([.. offered.Where(command => command.OffersInShortcuts)])), shortcuts.Numbered(catalog),
            shortcuts.Fixed(catalog), shortcuts.IsCustomized);
    }

    /// Who answers to `keys` over `offered`. Takes the device lock.
    internal ShortcutHolders ShortcutHolders(KeyCombination keys, IReadOnlyList<BrowserCommand> offered) {
        var caps = KeyCap.Of(keys, platform);
        if (ShortcutChord.Usable(keys, platform) is not { } chord) return new(caps, [], Fixed: null);
        IReadOnlyList<ShortcutBinding> bindings;
        lock (gate) bindings = Shortcuts(offered).Bindings;
        IReadOnlyList<BrowserCommand> Answering(Func<ShortcutBinding, bool> answers) =>
            [.. bindings.Where(answers).Select(binding => binding.Command)];
        bool IsChord(KeyCombination? held) => held is not null && ShortcutChord.Of(held) == chord;
        var holders = Answering(binding => IsChord(binding.Keys));
        if (holders.Count == 0) holders = Answering(binding => binding.Alternates.Any(alternate => IsChord(alternate.Keys)));
        var kept = FixedShortcut.Holding(chord, platform);
        return new(caps, holders, kept is { GivesWay: true } && holders.Count > 0 ? null : kept);
    }

    /// The chord `keys` spell, `InvalidShortcut` for keys that can never be
    /// one, or `ShortcutIsFixed` for keys the platform keeps.
    internal ShortcutChord Chord(KeyCombination keys) {
        var chord = ShortcutChord.Usable(keys, platform) ?? throw new Rejected(new InvalidShortcut(keys));
        return FixedShortcut.Holding(chord, platform) is { GivesWay: false } kept ? throw new Rejected(new ShortcutIsFixed(kept)) : chord;
    }

    #endregion
}
