using System.Security.Cryptography;
using System.Text;

namespace CrestCore.Contracts;

/// Every identity the layout gives something it makes again each time it is
/// asked, rather than keeping one it made once: the layout today's settings
/// describe, a piece's one button, the buttons a field holds without naming
/// them, a bar's wrapped row and a corner's row. Each is named here, and made from its name, so
/// one is the same every time, an edit made to it stays attached to it, and
/// no identity is written out anywhere else.
internal static class LayoutFixedIds {
    #region Static Variables

    /// The row of window buttons at the top of the compatible layout's
    /// sidebar.
    public static readonly Guid LightsRow = Compatible("row.lights");

    /// The Flexible Space after the compatible layout's sidebar button.
    public static readonly Guid LightsSpace = Compatible("space");

    /// The row at the foot of the compatible layout's sidebar.
    public static readonly Guid FootRow = Compatible("row.foot");

    /// The compatible layout's top bar row.
    public static readonly Guid BarRow = Compatible("row.bar");

    /// The second row of a bar whose one row wraps in a narrow window.
    public static readonly Guid WrappedRow = Named("row.wrapped");

    #endregion

    #region Actions - Identifying

    /// The compatible layout's piece that is `part`.
    public static Guid Compatible(LayoutPart part) => Compatible(part.Name);

    /// The compatible layout's group whose first button runs `command`.
    public static Guid CompatibleGroup(BrowserCommand command) => Compatible("group." + command.Name);

    /// The button that runs `command` in the compatible layout, the same one
    /// whether it stands alone or in a group.
    public static Guid CompatibleButton(BrowserCommand command) => Cell(Compatible(LayoutPart.Of(command)));

    /// The row of the button `part` in the system's column, which holds each
    /// of its buttons in a row of its own.
    public static Guid ColumnRow(LayoutPart part) => Named("row.column." + part.Name);

    /// The one button of the piece of actions `piece`, whose place in the
    /// layout is the piece's; and, where a layout already holds `piece` as a
    /// button, the next identity to try for another.
    public static Guid Cell(Guid piece) => Named($"cell.{piece}");

    /// The button that runs `command` the field `field` holds while it names
    /// none of its own.
    public static Guid Held(Guid field, BrowserCommand command) => Named($"held.{field}.{command.Name}");

    /// The Site Controls the field `field` holds while a page's prompts ask
    /// from it though it holds none.
    public static Guid Asking(Guid field) => Named($"asking.{field}");

    /// The row the corner `corner` draws its pieces in while it is a corner
    /// of its own.
    public static Guid CornerRow(string corner) => Named("row.corner." + corner);

    private static Guid Compatible(string name) => Named("compatible." + name);

    /// The identity `name` names, the same every time.
    private static Guid Named(string name) => new(SHA256.HashData(Encoding.UTF8.GetBytes("crest.layout." + name)).AsSpan(0, 16));

    #endregion
}
