using CrestCore.Application;

namespace CrestCore.Contracts;

/// The color a Space's plain symbol takes in the Space switcher where its own `Colors` can't all be told
/// from what it lies on, each of `Grounds`, beside a sidebar whose text reads `Text`. It reads no state, so
/// a host may ask it without an app.
public sealed record SpaceSymbolInk(IReadOnlyList<BrandColor> Colors, IReadOnlyList<BrandColor> Grounds, SpaceTextTone Text)
    : StandaloneQuery<SymbolInk> {
    #region Actions - Answering

    internal override SymbolInk Answer(StandaloneContext context) => new(new ColorPalette(Grounds).Ink(Colors, Text));

    #endregion
}

/// The color a symbol is inked in, or none where it keeps its own.
public sealed record SymbolInk(BrandColor? Color);
