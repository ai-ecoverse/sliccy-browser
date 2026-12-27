using System.Globalization;

using CrestCore.Contracts;
using CrestCore.Domain;

namespace CrestCore.Application;

/// Address labels, search and duplicate matching used by the native desktop vault.
internal static class AddressPresentation {
    #region Actions - Presentation

    internal static string OneLine(AddressRecord address) => Join(" · ",
        [Join(" ", [address.GivenName, address.FamilyName]), address.StreetLines.FirstOrDefault() ?? "",
            Locality(address)]);

    /// The city, region and postal code, in the order the address's country writes them.
    private static string Locality(AddressRecord address) {
        var country = Country.Coded(address.Country);
        var region = country?.RegionNamed(address.Region)?.Code ?? address.Region;
        return (country?.LocalityOrder ?? LocalityOrder.PostalCodeFirst).Line(address.City, region, address.PostalCode);
    }

    internal static string Title(AddressRecord address) => string.IsNullOrWhiteSpace(address.Label)
        ? OneLine(address) : address.Label;

    internal static IReadOnlyList<SavedAddress> Search(IReadOnlyList<SavedAddress> records, string search) {
        var words = search.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        return [.. records.Where(entry => Matches(entry.Record, words))
            .OrderBy(entry => entry.Record.Label, StringComparer.CurrentCultureIgnoreCase)];
    }

    internal static string CountryName(Country country) {
        try {
            return new RegionInfo(country.Code).DisplayName;
        } catch (ArgumentException) {
            return country.Names[0];
        }
    }

    private static bool Matches(AddressRecord address, IReadOnlyList<string> words) {
        if (words.Count == 0) return true;
        string text = Join(" ", [address.Label, address.GivenName, address.AdditionalName, address.FamilyName,
            address.Organization, .. address.StreetLines, address.City, address.Region, address.PostalCode, address.Country,
            address.Phone, address.Email, Country.Coded(address.Country) is { } country ? CountryName(country) : ""]);
        return words.All(word => CultureInfo.CurrentCulture.CompareInfo.IndexOf(text, word,
            CompareOptions.IgnoreCase | CompareOptions.IgnoreNonSpace) >= 0);
    }

    private static string Join(string separator, string[] parts) =>
        string.Join(separator, parts.Where(part => !string.IsNullOrWhiteSpace(part)));

    #endregion

    #region Actions - Duplicates

    internal static bool SameLocation(AddressRecord saved, AddressRecord proposed) =>
        saved.Lines.SequenceEqual(proposed.Lines, StringComparer.Ordinal)
        && string.Equals(saved.PostalCode, proposed.PostalCode, StringComparison.Ordinal)
        && string.Equals(saved.City, proposed.City, StringComparison.OrdinalIgnoreCase)
        && string.Equals(saved.Region, proposed.Region, StringComparison.OrdinalIgnoreCase)
        && string.Equals(saved.Country, proposed.Country, StringComparison.OrdinalIgnoreCase);

    #endregion
}
