using System.Text;

namespace CrestCore.Domain;

/// What a person typed into the palette, trimmed and folded once into its
/// whitespace-separated terms, so every candidate is matched against the same
/// folded text. Folding lowers case, and treats a final sigma as a sigma.
public sealed class PaletteQuery {
    #region Static Variables

    /// What a term matched in a row's detail scores less than the same match
    /// in its title.
    private const int DetailPenalty = 150;
    /// A word typed as the initials of a title's words.
    private const int InitialsPoints = 250;
    /// A word whose letters appear in a title in order.
    private const int SubsequencePoints = 150;
    private static readonly Rune FinalSigma = new('ς');
    private static readonly Rune Sigma = new('σ');
    /// What a title puts before the name of the site it belongs to, as in
    /// "Inbox (3) – Mail" or "#general | Chat".
    private static readonly string[] SiteNameSeparators = [" - ", " – ", " — ", " | ", " · "];
    /// The fewest characters of one word that may name a title's site.
    private const int MinimumSiteNameLength = 3;
    /// The small accented letters matching ignores, from `à` on, each as the
    /// letter without its accent; one that has none stands for itself.
    private const string Unaccented = "aaaaaaæceeeeiiiiðnooooo÷øuuuuyþyAaAaAaCcCcCcCcDdĐđEeEeEeEeEeGgGgGgGgHhĦħIiIiIiIiIıĲĳJjKkĸLlLlLlĿŀŁłNnNnNnŉŊŋ"
        + "OoOoOoŒœRrRrRrSsSsSsSsTtTtŦŧUuUuUuUuUuUuWwYyYZzZzZzſ";
    private const int FirstAccented = 'à';

    #endregion

    #region Variables

    /// The text as typed, trimmed.
    public string Text { get; }

    /// Nothing but whitespace was typed.
    public bool IsEmpty => terms.Length == 0;

    /// One word of at least two characters with nothing typed after it,
    /// which may name a place, such as a tab or a site, rather than a search.
    public bool IsName { get; }

    /// One letter or digit alone, which among shortcuts means the key it types.
    internal bool IsOneKey => terms is [{ Length: 1 } term] && !IsBoundary(term[0]);

    /// The one typed word long enough to abbreviate a title, or null.
    private Rune[]? Abbreviation => terms is [{ Length: >= 2 } term] ? term : null;

    private readonly Rune[][] terms;

    #endregion

    #region Constructors

    public PaletteQuery(string typed) {
        ArgumentNullException.ThrowIfNull(typed);
        Text = typed.Trim();
        List<Rune[]> found = [];
        List<Rune> current = [];
        foreach (var rune in Text.EnumerateRunes()) {
            if (IsWhitespace(rune)) {
                if (current.Count > 0) found.Add([.. current]);
                current.Clear();
                continue;
            }
            current.Add(Folded(rune));
        }
        if (current.Count > 0) found.Add([.. current]);
        terms = [.. found];
        IsName = terms.Length == 1 && terms[0].Length >= 2 && typed.TrimStart().Length == Text.Length;
    }

    #endregion

    #region Actions - Scoring

    /// How well every term matches `title`, or else `detail` for less, as the
    /// average points of each term's best match; null when a term matches
    /// neither or nothing was typed.
    public int? Score(string title, string detail = "") {
        ArgumentNullException.ThrowIfNull(title);
        ArgumentNullException.ThrowIfNull(detail);
        if (IsEmpty) return null;
        int total = 0;
        foreach (var term in terms) {
            if (Match(term, title) is { } inTitle) {
                total += inTitle.Points;
                continue;
            }
            if (detail.Length > 0 && Match(term, detail) is { } inDetail) {
                total += Math.Max(0, inDetail.Points - DetailPenalty);
                continue;
            }
            return null;
        }
        return total / terms.Length;
    }

    /// Whether what was typed, as one text, starts `text`, ignoring case:
    /// "amazon" starts "amazon.de/" and "crest br" starts "Crest Browser".
    public bool Prefixes(string text) => MatchesText(text, allowsSuffix: true);

    /// Whether the whole text matches the query using the same folding as a prefix.
    internal bool MatchesExactly(string text) => MatchesText(text, allowsSuffix: false);

    private bool MatchesText(string text, bool allowsSuffix) {
        ArgumentNullException.ThrowIfNull(text);
        if (IsEmpty) return false;
        var enumerator = text.EnumerateRunes();
        bool hasCurrent = enumerator.MoveNext();
        for (int index = 0; index < terms.Length; index++) {
            if (index > 0) {
                if (!hasCurrent || !IsWhitespace(enumerator.Current)) return false;
                while (hasCurrent && IsWhitespace(enumerator.Current)) hasCurrent = enumerator.MoveNext();
            }
            foreach (var rune in terms[index]) {
                if (!hasCurrent) return false;
                var current = IsWhitespace(enumerator.Current) ? new Rune(' ') : Folded(enumerator.Current);
                if (current != rune) return false;
                hasCurrent = enumerator.MoveNext();
            }
        }
        return allowsSuffix || !hasCurrent;
    }

    /// Whether one word of at least three characters starts the name of the
    /// site `title` ends with, after its last separator: "mail" starts
    /// "Inbox (3) – Mail", while a word elsewhere in the title does not.
    public bool PrefixesSiteName(string title) {
        ArgumentNullException.ThrowIfNull(title);
        if (terms.Length != 1 || terms[0].Length < MinimumSiteNameLength) return false;
        int start = -1;
        foreach (var separator in SiteNameSeparators) {
            int found = title.LastIndexOf(separator, StringComparison.Ordinal);
            if (found >= 0) start = Math.Max(start, found + separator.Length);
        }
        return start > 0 && Prefixes(title[start..].TrimStart());
    }

    /// How well one typed word abbreviates `title`: as the initials of its
    /// words, or as letters it holds in order; null for neither.
    public int? Abbreviates(string title) => Initials(title) ?? Scatters(title);

    /// How well one typed word is the initials of `title`'s words, as "tsv"
    /// is Toggle Split View's; null when it is not.
    public int? Initials(string title) {
        ArgumentNullException.ThrowIfNull(title);
        if (Abbreviation is not { } term) return null;
        List<Rune> initials = [];
        Rune? previous = null;
        foreach (var rune in title.EnumerateRunes()) {
            if (!IsBoundary(rune) && (previous is not { } before || IsBoundary(before))) initials.Add(rune);
            previous = rune;
        }
        return initials.Count >= term.Length && term.Select((rune, index) => IsSameLetter(initials[index], rune)).All(matches => matches)
            ? InitialsPoints : null;
    }

    /// How well `title` holds the letters of one typed word in order, whatever
    /// stands between them; null when it does not.
    public int? Scatters(string title) {
        ArgumentNullException.ThrowIfNull(title);
        if (Abbreviation is not { } term) return null;
        int found = 0;
        foreach (var rune in title.EnumerateRunes())
            if (found < term.Length && IsSameLetter(rune, term[found])) found++;
        return found == term.Length ? SubsequencePoints : null;
    }

    /// The word of `detail` that what was typed was found by where `title`
    /// does not hold it, or null when `title` holds every term.
    internal string? WordOutside(string title, string detail) {
        foreach (var term in terms)
            if (Match(term, title) is null && Place(term, detail) is { } place) return WordAt(place.Offset, detail);
        return null;
    }

    private static string WordAt(int offset, string text) {
        int start = offset, end = offset;
        while (start > 0 && !char.IsWhiteSpace(text[start - 1])) start--;
        while (end < text.Length && !char.IsWhiteSpace(text[end])) end++;
        return text[start..end];
    }

    /// Whether every term names a shortcut's keys: part of them as `written`,
    /// or the start of a word they are read as, `spoken`. One letter or digit
    /// alone names only the key it types.
    internal bool NamesKeys(string written, string spoken) => !IsEmpty && terms.All(term => {
        bool isOneKey = term.Length == 1 && !IsBoundary(term[0]);
        if (!isOneKey && Match(term, written) is not null) return true;
        return spoken.Split(' ').Any(word => isOneKey ? word.EnumerateRunes().Count() == 1 && Match(term, word) is not null
            : Match(term, word) == TextMatch.TextStart);
    });

    /// The best place `term` appears in `text`: where it starts the text, where
    /// it starts a word, or anywhere else; null when it does not appear.
    private static TextMatch? Match(Rune[] term, string text) => Place(term, text)?.Match;

    /// That place, with its UTF-16 offset.
    private static (TextMatch Match, int Offset)? Place(Rune[] term, string text) {
        (TextMatch Match, int Offset)? best = null;
        Rune? previous = null;
        var runes = text.EnumerateRunes();
        int index = 0;
        foreach (var rune in runes) {
            if (IsSameLetter(rune, term[0]) && Matches(term, text, index)) {
                var match = previous is not { } before ? TextMatch.TextStart
                    : IsBoundary(before) ? TextMatch.WordStart : TextMatch.Inside;
                if (match == TextMatch.TextStart) return (match, index);
                if (best is null || best.Value.Match.Better(match) != best.Value.Match) best = (match, index);
                if (match == TextMatch.WordStart) return best;
            }
            previous = rune;
            index += rune.Utf16SequenceLength;
        }
        return best;
    }

    /// Whether `term` appears in `text` from the UTF-16 offset `start`.
    private static bool Matches(Rune[] term, string text, int start) {
        int position = start;
        foreach (var expected in term) {
            if (position >= text.Length || Rune.DecodeFromUtf16(text.AsSpan(position), out var rune, out int length)
                != System.Buffers.OperationStatus.Done || !IsSameLetter(rune, expected)) return false;
            position += length;
        }
        return true;
    }

    #endregion

    #region Actions - Folding

    private static Rune Folded(Rune rune) {
        if (rune.IsAscii) return rune.Value is >= 'A' and <= 'Z' ? new Rune(rune.Value + 32) : rune;
        if (rune == FinalSigma) return Sigma;
        return Rune.IsUpper(rune) ? Rune.ToLowerInvariant(rune) : rune;
    }

    /// Whether `rune` is the folded `letter`, whatever accent either has.
    private static bool IsSameLetter(Rune rune, Rune letter) {
        var folded = Folded(rune);
        if (folded == letter) return true;
        if (folded.IsAscii && letter.IsAscii) return false;
        return WithoutAccent(folded) == WithoutAccent(letter);
    }

    private static Rune WithoutAccent(Rune folded) {
        int index = folded.Value - FirstAccented;
        return index >= 0 && index < Unaccented.Length ? new Rune(Unaccented[index]) : folded;
    }

    private static bool IsWhitespace(Rune rune) => rune.IsAscii ? rune.Value is ' ' or '\t' : Rune.IsWhiteSpace(rune);

    /// A character that ends a word: anything but a letter or a number.
    private static bool IsBoundary(Rune rune) {
        if (rune.IsAscii) return !(rune.Value is >= '0' and <= '9' or >= 'A' and <= 'Z' or >= 'a' and <= 'z');
        return !(Rune.IsLetter(rune) || Rune.IsNumber(rune));
    }

    #endregion
}
