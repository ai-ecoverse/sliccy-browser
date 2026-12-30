using CrestCore.Domain;

namespace CrestCore.Contracts;

/// An order a list of saved passwords can show them in. A sort travels as its
/// index in `All`, so `All` is append-only.
public sealed class PasswordSort {
    #region Static Variables

    /// By the name each login shows, as the list opens.
    public static readonly PasswordSort ByName = new(name: "name", title: "Name",
        arrange: passwords => passwords.OrderBy(password => password.ShownName, NumberedTextComparer.Current));
    /// By site alone, whatever name a login was given.
    public static readonly PasswordSort BySite = new(name: "site", title: "Website",
        arrange: passwords => passwords.OrderBy(password => password.Origin.Host, NumberedTextComparer.Current));
    /// The most recently used first, and those never used last.
    public static readonly PasswordSort ByLastUse = new(name: "lastUsed", title: "Last Used",
        arrange: passwords => passwords.OrderByDescending(password => password.LastUsedAt));
    /// The most recently changed password first. A login saved before Crest
    /// kept that date counts from when anything about it last changed.
    public static readonly PasswordSort ByLastChange = new(name: "changed", title: "Last Changed",
        arrange: passwords => passwords.OrderByDescending(password => password.PasswordChangedAt ?? password.UpdatedAt));

    public static IReadOnlyList<PasswordSort> All { get; } = [ByName, BySite, ByLastUse, ByLastChange];

    #endregion

    #region Variables

    public string Name { get; }

    /// What the sort menu calls the order.
    [Localized]
    public string Title { get; }

    private readonly Func<IEnumerable<ListedPassword>, IOrderedEnumerable<ListedPassword>> arrange;

    #endregion

    #region Constructors

    private PasswordSort(string name, string title, Func<IEnumerable<ListedPassword>, IOrderedEnumerable<ListedPassword>> arrange) {
        Name = name;
        Title = title;
        this.arrange = arrange;
    }

    #endregion

    #region Actions - Lookup

    public static PasswordSort? Named(string? name) => All.FirstOrDefault(sort => sort.Name == name);

    #endregion

    #region Actions - Ordering

    /// `passwords` in this order, and by site, then username, then identity,
    /// where it places several alike.
    internal IEnumerable<ListedPassword> Order(IEnumerable<ListedPassword> passwords) =>
        arrange(passwords).ThenBy(password => password.Origin.Host, NumberedTextComparer.Current)
            .ThenBy(password => password.Username, NumberedTextComparer.Current).ThenBy(password => password.Id);

    #endregion
}
