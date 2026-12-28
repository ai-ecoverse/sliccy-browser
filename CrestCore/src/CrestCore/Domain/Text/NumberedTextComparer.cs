using System.Globalization;
using System.Text.RegularExpressions;

namespace CrestCore.Domain;

/// Orders text as a person sorts it: as `culture` does, with each run of
/// digits compared as a number, so `user2` comes before `user10`, and the
/// shorter first where only leading zeros differ. The runtime's own
/// `CompareOptions.NumericOrdering` is refused on iPhone and iPad.
internal sealed partial class NumberedTextComparer(CompareInfo culture, CompareOptions options) : IComparer<string> {
    #region Static Variables

    /// The order of the person's own language, in which case and accents
    /// decide only between texts that are otherwise the same.
    internal static NumberedTextComparer Current => new(CultureInfo.CurrentCulture.CompareInfo, CompareOptions.None);

    #endregion

    #region Actions - Comparing

    public int Compare(string? x, string? y) {
        if (x is null || y is null) return string.CompareOrdinal(x, y);
        int digits = Math.Max(LongestNumber(x), LongestNumber(y));
        int order = culture.Compare(Padded(x, digits), Padded(y, digits), options);
        return order != 0 ? order : x.Length.CompareTo(y.Length);
    }

    /// `text` with zeros before each number until it has `digits` digits, so
    /// comparing the numbers digit by digit compares their values.
    private static string Padded(string text, int digits) =>
        digits < 2 ? text : Numbers().Replace(text, number => number.Value.PadLeft(digits, '0'));

    private static int LongestNumber(string text) {
        int longest = 0;
        foreach (var number in Numbers().EnumerateMatches(text)) longest = Math.Max(longest, number.Length);
        return longest;
    }

    [GeneratedRegex(@"\d+")]
    private static partial Regex Numbers();

    #endregion
}
