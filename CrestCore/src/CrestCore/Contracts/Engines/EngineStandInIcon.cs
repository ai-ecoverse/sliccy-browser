namespace CrestCore.Contracts;

/// An image an engine reports as a page's icon until the site's own arrives,
/// or for good when the site has none. The engine doesn't say which it
/// reported, so whoever waits for a site's own icon knows a stand-in by its
/// bytes. One it doesn't know is only shown as an icon would be. `All` is
/// append-only.
public sealed class EngineStandInIcon {
    #region Static Variables

    /// Chromium's globe while the app is dark.
    public static readonly EngineStandInIcon ChromiumGlobe = new(name: "chromiumGlobe",
        digest: "b58f97480e93012f1d5b1b6c69548bb64761f411e16604386792d2a7a778b604");

    /// Chromium's globe while the app is light.
    public static readonly EngineStandInIcon ChromiumLightGlobe = new(name: "chromiumLightGlobe",
        digest: "77091add9431ab40a8eafec5205b9f503b4bf5f02860522294b3427af4b15dd9");

    public static IReadOnlyList<EngineStandInIcon> All { get; } = [ChromiumGlobe, ChromiumLightGlobe];

    #endregion

    #region Variables

    public string Name { get; }

    /// The SHA-256 of the image's bytes, in lowercase hexadecimal.
    public string Digest { get; }

    #endregion

    #region Constructors

    private EngineStandInIcon(string name, string digest) {
        Name = name;
        Digest = digest;
    }

    #endregion
}
