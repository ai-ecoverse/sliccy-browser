namespace CrestCore.Contracts;

/// Where commands register as they are made. It names none of them.
internal static class CommandRegistry {
    #region Static Variables

    private static readonly List<BrowserCommand> Declared = [];

    #endregion

    #region Actions - Registration

    internal static void Add(BrowserCommand command) => Declared.Add(command);

    /// Every command, by section and then as its section's file declares
    /// them, once no two share a name, one of them former, or default keys on a
    /// platform.
    internal static IReadOnlyList<BrowserCommand> Sealed() {
        Distinguish("name", Declared.SelectMany(command => command.FormerNames.Prepend(command.Name).Select(name => (name, command))));
        Distinguish("default keys", Declared.SelectMany(command => command.DefaultShortcuts.Concat(command.AlternateShortcuts).Select(shortcut =>
            ((shortcut.Platform.Name, shortcut.Keys), command))));
        return [.. CommandSection.All.SelectMany(section => Declared.Where(command => command.Section == section))];
    }

    /// Throws naming the commands that hold the same `fact`, which would
    /// leave a stored choice or a key press with two commands to find.
    private static void Distinguish<TKey>(string fact, IEnumerable<(TKey Key, BrowserCommand Command)> held) {
        if (held.GroupBy(pair => pair.Key).FirstOrDefault(pairs => pairs.Count() > 1) is not { } shared) return;
        string names = string.Join(" and ", shared.Select(pair => pair.Command.Name));
        throw new InvalidOperationException($"{names} share the {fact} {shared.Key}.");
    }

    #endregion
}
