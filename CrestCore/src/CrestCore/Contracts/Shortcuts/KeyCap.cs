using System.Globalization;

using CrestCore.Domain;

namespace CrestCore.Contracts;

/// One key of a shortcut, as its box shows it: `Text`, a glyph or what the
/// key types, or its `Name`'s title where there is none. It is read as its
/// name's spoken form, or as `Text` where it has no name. A shortcut's keys
/// come in the order the platform writes them, which no language mirrors.
public sealed record KeyCap(string? Text, KeyName? Name) {
    #region Actions - Creation

    /// The keys of `keys` as `platform` writes them, its modifiers first, and
    /// alone where `keys` names no key.
    internal static IReadOnlyList<KeyCap> Of(KeyCombination keys, DevicePlatform platform) => [
        .. ModifierKey.Of(platform).Where(modifier => keys.Modifiers.HasFlag(modifier.Flag)).Select(modifier => modifier.Cap),
        .. keys.Key.Length == 0 ? [] : new[] {
            keys.IsSpecialKey ? OfSpecial(keys.Key, platform)
                : new KeyCap(keys.Key.ToUpper(CultureInfo.InvariantCulture), KeyName.OfCharacter(keys.Key))
        }
    ];

    /// The special key stored as `name`; one this build does not know shows
    /// that name.
    private static KeyCap OfSpecial(string name, DevicePlatform platform) =>
        ShortcutSpecialKey.Named(name) is { } key ? key.Cap(platform) : new(name, Name: null);

    #endregion

    #region Actions - Writing

    /// `caps` in one piece of English text, as `platform` writes a shortcut.
    internal static string Written(IReadOnlyList<KeyCap> caps, DevicePlatform platform) =>
        string.Join(platform.HasCommandKey ? "" : "+", caps.Select(cap => cap.Text ?? cap.Name?.Title));

    #endregion
}
