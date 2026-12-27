using CrestCore.Contracts;

namespace CrestCore.Domain;

/// A modifier a shortcut can hold and the key that stands for it.
internal sealed record ModifierKey(ShortcutModifiers Flag, KeyCap Cap) {
    #region Static Variables

    /// The order the Mac and iPad write modifiers in, each with its glyph.
    private static readonly IReadOnlyList<ModifierKey> WithCommandKey = [
        new(ShortcutModifiers.Control, new("⌃", KeyName.Control)), new(ShortcutModifiers.Option, new("⌥", KeyName.Option)),
        new(ShortcutModifiers.Shift, new("⇧", KeyName.Shift)), new(ShortcutModifiers.Command, new("⌘", KeyName.Command))
    ];

    /// The order Windows writes modifiers in, each in words.
    private static readonly IReadOnlyList<ModifierKey> WithoutCommandKey = [
        new(ShortcutModifiers.Control, new(Text: null, KeyName.WindowsLogo)), new(ShortcutModifiers.Command, new(Text: null, KeyName.Ctrl)),
        new(ShortcutModifiers.Option, new(Text: null, KeyName.Alt)), new(ShortcutModifiers.Shift, new(Text: null, KeyName.Shift))
    ];

    #endregion

    #region Actions - Lookup

    /// Every modifier in the order `platform` writes them.
    public static IReadOnlyList<ModifierKey> Of(DevicePlatform platform) => platform.HasCommandKey ? WithCommandKey : WithoutCommandKey;

    #endregion
}
