namespace CrestCore.Contracts;

/// How a piece stands where a layout puts it: down a wide side's column, down
/// a rail, or across a bar or a side's row. Each form reads its own span of
/// a kind, so nothing asks which form it is. A form travels as its index in
/// `All`, so `All` is append-only.
public sealed class LayoutForm {
    #region Static Variables

    public static readonly LayoutForm Column = new(name: "column", isAcross: false, isRail: false, span: kind => kind.Side);

    public static readonly LayoutForm Rail = new(name: "rail", isAcross: false, isRail: true, span: kind => kind.Rail);

    public static readonly LayoutForm Row = new(name: "row", isAcross: true, isRail: false, span: kind => kind.Bar);

    public static IReadOnlyList<LayoutForm> All { get; } = [Column, Rail, Row];

    #endregion

    #region Variables

    public string Name { get; }

    /// Whether pieces stand one after another across it rather than down it.
    public bool IsAcross { get; }

    /// Whether it is a rail's single cell-wide column.
    public bool IsRail { get; }

    private readonly Func<LayoutPieceKind, LayoutSpan?> span;

    #endregion

    #region Constructors

    private LayoutForm(string name, bool isAcross, bool isRail, Func<LayoutPieceKind, LayoutSpan?> span) {
        Name = name;
        IsAcross = isAcross;
        IsRail = isRail;
        this.span = span;
    }

    #endregion

    #region Actions - Sizing

    /// How many units `kind` may take in this form, or null where it has no
    /// form of its own here.
    public LayoutSpan? Span(LayoutPieceKind kind) => span(kind);

    #endregion
}
