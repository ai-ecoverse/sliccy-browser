namespace CrestCore.Domain;

/// The order an address writes its city, region and postal code in on one
/// line. A part the address leaves empty leaves no space or comma behind.
internal sealed class LocalityOrder {
    #region Static Variables

    /// `10115 Berlin`, which leaves the region out.
    public static readonly LocalityOrder PostalCodeFirst = new((city, _, code) => [[code, city]]);

    /// `Portland, OR 97201`.
    public static readonly LocalityOrder CityThenRegion = new((city, region, code) => [[city], [region, code]]);

    /// `Toronto ON M5V 2T6`.
    public static readonly LocalityOrder CityRegionCode = new((city, region, code) => [[city, region, code]]);

    /// `London SW1A 1AA`, which leaves the region out.
    public static readonly LocalityOrder CityThenCode = new((city, _, code) => [[city, code]]);

    /// `Mumbai 400001, Maharashtra`.
    public static readonly LocalityOrder CityCodeThenRegion = new((city, region, code) => [[city, code], [region]]);

    #endregion

    #region Variables

    /// The line's parts, as groups a comma separates.
    private readonly Func<string, string, string, string[][]> groups;

    #endregion

    #region Constructors

    private LocalityOrder(Func<string, string, string, string[][]> groups) => this.groups = groups;

    #endregion

    #region Actions - Text

    public string Line(string city, string region, string postalCode) =>
        Join(", ", groups(city, region, postalCode).Select(group => Join(" ", group)));

    private static string Join(string separator, IEnumerable<string> parts) =>
        string.Join(separator, parts.Select(part => part.Trim()).Where(part => part.Length > 0));

    #endregion
}
