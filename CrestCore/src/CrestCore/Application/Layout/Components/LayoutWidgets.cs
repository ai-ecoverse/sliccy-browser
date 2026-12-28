using CrestCore.Contracts;

namespace CrestCore.Application;

/// The widgets as one deck: a card down a side, a capsule as tall as a
/// row's fields across a bar. Every layout keeps them, so a row never folds
/// them away.
internal sealed class LayoutWidgets(LayoutPiece piece) : LayoutComponent(piece) {
    #region Actions - Sizing Where It Draws

    /// Down a side in the editor, as tall as the deck's card.
    protected override double? FixedHeight(LayoutSizingFacts facts) =>
        !facts.IsHeld && !facts.SpansRows && facts.InEditor && facts.Form == LayoutForm.Column
            ? facts.Drawing.WidgetsHeight : base.FixedHeight(facts);

    #endregion

    #region Actions - Settings

    /// Down a wide side, whether the widgets show compact or as cards.
    public override IEnumerable<LayoutPieceRow> Settings(DescribedPiece piece) => piece.StandsInColumn
        ? [DescribedPiece.Choice(LayoutPieceSetting.WidgetLook, WidgetLook.All, piece.WidgetLook,
            look => new SettingsWidgetLookText(look), look => new ChooseWidgetLook(look))] : [];

    #endregion
}
