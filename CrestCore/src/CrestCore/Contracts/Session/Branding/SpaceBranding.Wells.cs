namespace CrestCore.Contracts;

/// A Space's colors as the color well picks them and the sidebar, crest and icon draw them: each one color,
/// or a gradient of its kind toward its angle. A Space is two wells, Background and Accent, the palette's
/// first two colors, each running on into the further colors its own gradient keeps, which builds before
/// gradients ignore, drawing the first. Its third color, Pattern, is a shade of Background until a sidebar
/// pattern shows it. A Space from before the wells may draw its colors as one gradient, or give its icon a
/// color of its own.
public sealed partial record SpaceBranding {
    #region Variables

    /// The palette's Background, or Crest's indigo for a palette with none.
    internal BrandColor BackgroundColor => PaletteColor(SpaceWell.Background) ?? DefaultColor;

    /// The color selected tabs and the window's accent wear: the palette's Accent, or its Background.
    internal BrandColor PrimaryColor => PaletteColor(SpaceWell.Accent) ?? BackgroundColor;

    /// The sidebar's color for a Space that draws its colors as one gradient: those colors, as its
    /// gradient runs.
    internal ColorFill SidebarFill => new(Colors.Colors, GradientKind ?? SpaceGradientKind.Linear, GradientAngle);

    /// The Space's Background, which the sidebar wears.
    internal ColorFill BackgroundFill => ThemeMode == SpaceThemeMode.Gradient ? SidebarFill : SlotFill(SpaceWell.Background.Slot);

    /// The Space's Accent: the color its crest's emblem and border, its icon and its highlights wear. An
    /// icon given a color of its own before the wells keeps wearing it until the Accent is set.
    internal ColorFill AccentFill =>
        SymbolColor is { } symbol ? ColorFill.Running(symbol, SymbolGradient) : SlotFill(SpaceWell.Accent.Slot);

    /// The Space's Pattern, which a sidebar pattern and a crest's field wear.
    internal ColorFill PatternFill => SlotFill(SpaceWell.Pattern.Slot);

    /// Whether the sidebar draws a pattern, which shows the Pattern color.
    internal bool ShowsPattern => ThemeMode == SpaceThemeMode.Banner && BannerPattern != SpaceBannerPattern.Solid;

    /// The sidebar pattern the look wears, which its pattern tile shows chosen: its own, or Solid for a sidebar
    /// that draws its colors as one gradient.
    internal SpaceBannerPattern WornPattern => ThemeMode == SpaceThemeMode.Gradient ? SpaceBannerPattern.Solid : BannerPattern;

    /// Whether the crest wears the Space's colors, each layer its role's.
    internal bool CrestFollowsSpace =>
        Crest.Palette is null && CrestLayer.All.All(layer => layer.ColorIndex(Crest) == layer.Role.Slot);

    /// Whether every crest layer already has a palette entry of its own.
    private bool HasLayeredCrestPalette =>
        Crest.Palette?.Colors.Count == CrestLayer.All.Count
        && CrestLayer.All.All(layer => layer.ColorIndex(Crest) == layer.Slot);

    #endregion

    #region Actions - Fills

    /// The palette's color at `slot`, or its last for a slot past its end, with the gradient it runs into.
    internal ColorFill SlotFill(int slot) =>
        ColorFill.Running(Colors.Colors.ElementAtOrDefault(slot) ?? Colors.Colors.LastOrDefault() ?? DefaultColor,
            ColorGradients?.Slots.ElementAtOrDefault(slot));

    /// The fill a crest layer drawn from palette entry `index` wears, with the gradient that entry runs
    /// into: the crest's own palette's when it keeps one, or else the Space's.
    internal ColorFill CrestEntryFill(int index) {
        if (Crest.Palette is not { Colors.Count: > 0 } palette) return SlotFill(index);
        return ColorFill.Running(palette.Colors.ElementAtOrDefault(index) ?? palette.Colors[0],
            Crest.PaletteGradients?.Slots.ElementAtOrDefault(index));
    }

    /// The palette's color in `well`'s slot, or null for a palette that stops before it.
    private BrandColor? PaletteColor(SpaceWell well) => Colors.Colors.ElementAtOrDefault(well.Slot);

    #endregion

    #region Actions - Setting

    /// This look with its Background `fill`. A Space that drew its colors as one gradient takes its
    /// wells on a solid sidebar, keeping the Accent it showed, and a sidebar with no pattern a Pattern
    /// shaded from the Background.
    internal SpaceBranding WithBackgroundFill(ColorFill fill) {
        ArgumentNullException.ThrowIfNull(fill);
        var accent = AccentFill;
        var banner = ThemeMode == SpaceThemeMode.Gradient
            ? this with { ThemeMode = SpaceThemeMode.Banner, BannerPattern = SpaceBannerPattern.Solid, ColorGradients = null }
            : this;
        var set = banner.WithSlotFill(fill, SpaceWell.Background.Slot).WithSlotFill(accent, SpaceWell.Accent.Slot);
        return set.BannerPattern == SpaceBannerPattern.Solid ? set.WithSlotFill(fill.Shaded, SpaceWell.Pattern.Slot) : set;
    }

    /// This look with its Accent `fill`, which an icon with a color of its own then follows.
    internal SpaceBranding WithAccentFill(ColorFill fill) =>
        (this with { SymbolColor = null, SymbolGradient = null }).WithSlotFill(fill, SpaceWell.Accent.Slot);

    /// This look with the palette's color at `slot` the fill, giving the palette every color up to that
    /// one.
    internal SpaceBranding WithSlotFill(ColorFill fill, int slot) {
        ArgumentNullException.ThrowIfNull(fill);
        var first = fill.Colors[0];
        List<BrandColor> colors = [.. Colors.Colors];
        while (colors.Count <= slot) colors.Add(colors.LastOrDefault() ?? first);
        colors[slot] = first;
        return this with { Colors = new(colors), ColorGradients = Gradients(ColorGradients, fill, slot), HasCustomAppearance = true };
    }

    /// This look drawing `pattern` on the sidebar, in the Space's wells.
    /// The solid sidebar takes its Pattern back as a shade of its Background.
    internal SpaceBranding WearingPattern(SpaceBannerPattern pattern) {
        ArgumentNullException.ThrowIfNull(pattern);
        var look = ThemeMode == SpaceThemeMode.Gradient ? WithBackgroundFill(BackgroundFill) : this;
        look = look with { BannerPattern = pattern };
        if (pattern == SpaceBannerPattern.Solid) look = look.WithSlotFill(look.BackgroundFill.Shaded, SpaceWell.Pattern.Slot);
        return look with { HasCustomAppearance = true };
    }

    /// This look with the crest wearing the Space's colors again, each layer its role's.
    internal SpaceBranding FollowingSpaceColors() {
        var crest = CrestLayer.All.Aggregate(Crest with { Palette = null, PaletteGradients = null },
            (current, layer) => layer.WithColorIndex(current, layer.Role.Slot));
        return this with { Crest = crest, HasCustomAppearance = true };
    }

    /// This look with `layer` painted `fill`. An icon's figure
    /// paints the Accent. The first time a crest layer is painted, the crest takes a palette of its own
    /// with an entry for each layer, copied from what each layer wears, gradients too.
    internal SpaceBranding WithCrestLayerFill(CrestLayer layer, ColorFill fill) {
        ArgumentNullException.ThrowIfNull(layer);
        ArgumentNullException.ThrowIfNull(fill);
        if (IconStyle == SpaceIconStyle.SimpleSymbol && layer.IsIconFigure) return WithAccentFill(fill);
        var wornGradients = HasLayeredCrestPalette
            ? Crest.PaletteGradients
            : new PaletteGradients([.. CrestLayer.All.Select(each => CrestEntryFill(each.ColorIndex(Crest)).GradientAfterFirst)]);
        var crest = Crest;
        if (!HasLayeredCrestPalette) {
            var source = Crest.LayerColors(Colors);
            BrandColor[] wornColors = [.. CrestLayer.All.Select(each => {
                int index = each.ColorIndex(crest);
                return index >= 0 && index < source.Count ? source[index] : source[0];
            })];
            crest = CrestLayer.All.Aggregate(crest with { Palette = new(wornColors) },
                (current, each) => each.WithColorIndex(current, each.Slot));
        }
        List<BrandColor> palette = [.. crest.Palette!.Colors];
        palette[layer.Slot] = fill.Colors[0];
        return this with {
            Crest = crest with {
                Palette = new(palette),
                PaletteGradients = Gradients(wornGradients, fill, layer.Slot)
            },
            HasCustomAppearance = true
        };
    }

    /// `gradients` with the gradient `fill` makes at `slot`, or null when every slot is plain.
    private static PaletteGradients? Gradients(PaletteGradients? gradients, ColorFill fill, int slot) {
        List<BrandGradient> slots = [.. gradients?.Slots ?? []];
        while (slots.Count <= slot) slots.Add(BrandGradient.Plain);
        slots[slot] = fill.GradientAfterFirst;
        return slots.All(gradient => gradient.IsPlain) ? null : new(slots);
    }

    #endregion
}
