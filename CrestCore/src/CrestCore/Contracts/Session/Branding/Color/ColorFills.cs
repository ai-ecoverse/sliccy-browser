namespace CrestCore.Contracts;

#region Fills

/// One stop of a drawn gradient: its color and where along the gradient it stands, from 0 to 1.
public sealed record DrawnStop(BrandColor Color, double Location);

/// A fill as every platform draws it: <see cref="Picked"/> as the person chose it, its color
/// halfway along, <see cref="Middle"/>, for a mark that wears one color, the tone that reads over its
/// first color, and what a well calls it. Each case carries what its renderer needs.
[ContractUnion(HasVisitor = true)]
public abstract record DrawnFill(ColorFill Picked, BrandColor Middle, SpaceTextTone TextTone, FillLabel Label) {
    #region Variables

    /// The fill a color popover opens on to edit this one: `Picked`, with a gradient of another kind run
    /// straight, as the Mac's `CrestColorPopover` runs it.
    [Resolved]
    public ColorFill Straight => Picked.Straight;

    #endregion
}

/// One color.
public sealed record SolidDrawnFill(ColorFill Picked, BrandColor Middle, SpaceTextTone TextTone, FillLabel Label)
    : DrawnFill(Picked, Middle, TextTone, Label);

/// A gradient along a line toward <see cref="Degrees"/>, 0 left to right and 90 top to bottom.
/// A renderer that blends neighbors perceptually draws <see cref="Bends"/>, and one that blends them in
/// sRGB draws the same gradient through <see cref="Stops"/>.
public sealed record LinearDrawnFill(ColorFill Picked, BrandColor Middle, SpaceTextTone TextTone, FillLabel Label,
    IReadOnlyList<DrawnStop> Bends, IReadOnlyList<DrawnStop> Stops, double Degrees) : DrawnFill(Picked, Middle, TextTone, Label);

/// A gradient out from the middle, with the <see cref="Bends"/> and <see cref="Stops"/> of a
/// <see cref="LinearDrawnFill"/>.
public sealed record RadialDrawnFill(ColorFill Picked, BrandColor Middle, SpaceTextTone TextTone, FillLabel Label,
    IReadOnlyList<DrawnStop> Bends, IReadOnlyList<DrawnStop> Stops) : DrawnFill(Picked, Middle, TextTone, Label);

/// A gradient round the middle from <see cref="Degrees"/> back to its first color. A renderer
/// that blends neighbors perceptually draws <see cref="Bends"/>, and one that cannot turn a gradient
/// draws <see cref="Sweep"/>, <see cref="ColorFill.SweepSamples"/> colors, one at the middle of each
/// equal wedge.
public sealed record AngularDrawnFill(ColorFill Picked, BrandColor Middle, SpaceTextTone TextTone, FillLabel Label,
    IReadOnlyList<DrawnStop> Bends, IReadOnlyList<BrandColor> Sweep, double Degrees) : DrawnFill(Picked, Middle, TextTone, Label);

#endregion

#region Paint

/// Everything a drawing of a Space needs, as the core works it out from the Space's look.
/// <see cref="Wells"/> are the Background, Accent and Pattern, by <see cref="SpaceWell.Slot"/>;
/// <see cref="Slots"/> are the palette's colors with the gradients they run into, which a sidebar
/// pattern draws; <see cref="CrestEntries"/> are the colors the crest's layer indices point into.
/// <see cref="SidebarColors"/> are the colors the sidebar's text lies over, each color the sidebar paints.
/// <see cref="Primary"/> is what selected tabs and the window's accent wear. The two tones are the
/// sidebar's text over a window whose own text reads dark (light) and light (dark), and over the same two
/// windows the icon shows when a plain symbol in the Accent can be told from the sidebar; where it can't, the
/// symbol takes the text's color. <see cref="Charge"/> is the figure the crest draws: its own charge, or its
/// heraldic symbol. <see cref="Banner"/> is how strongly the banner's layers draw under each
/// <see cref="BannerSetting"/>, in their order.
public sealed record SpacePaint(IReadOnlyList<DrawnFill> Wells, IReadOnlyList<DrawnFill> Slots,
    IReadOnlyList<DrawnFill> CrestEntries, IReadOnlyList<BrandColor> SidebarColors, BrandColor Primary,
    SpaceTextTone ToneOverPrimary, SpaceTextTone ToneInLightWindow, SpaceTextTone ToneInDarkWindow,
    bool IconShowsInLightWindow, bool IconShowsInDarkWindow,
    CrestCharge Charge, IReadOnlyList<BannerOpacity> Banner);

/// How strongly a banner's layers draw while the device is set as <see cref="Setting"/>: its
/// colors, <see cref="Field"/>, over the window's own background, and the readability
/// <see cref="Veil"/> over them, black under light text and white under dark. A look's grain is not
/// here, since each platform draws grain its own way.
public sealed record BannerOpacity(BannerSetting Setting, double Field, double Veil);

/// A look and everything drawing it needs.
public sealed record PaintedLook(SpaceBranding Look, SpacePaint Paint);

/// One color layer of a crest as the Studio's stage shows it: its drawn fill, whether the
/// look draws it, whether the stage shows it, the step that enables it, its caption and its hint. A
/// layer no step enables has neither a step nor a hint, and shows only while it is drawn.
public sealed record CrestLayerPaint(CrestLayer Layer, DrawnFill Fill, bool IsDrawn, bool IsShown,
    CrestStudioStep? EnablingStep, StudioText Title, StudioText? EnablingHint);

/// What a look has chosen at one of Crest Studio's steps, in a word or two, as a list of the steps shows it.
public sealed record CrestStepSummary(CrestStudioStep Step, StudioText Summary);

/// One part of a crest with every choice Crest Studio offers for it, in the order its gallery shows them.
public sealed record CrestPartGallery(CrestPart Part, IReadOnlyList<CrestPartTile> Tiles);

/// One choice of a crest's part: the name that is its own among the part's choices whatever the person
/// reads, its title, the edit that wears it, the look's crest wearing it as its tile draws it, and whether
/// the look's crest wears it now.
public sealed record CrestPartTile(string Name, StudioText Title, SpaceLookEdit Edit, PaintedLook Preview, bool IsWorn);

/// A house's crest in the icon picker: the house, the edit that wears its crest as the Space's icon, the look
/// wearing it as its tile draws it, and whether the look draws those arms now, wherever they started.
public sealed record StarterCrestTile(SpaceHouse House, SpaceLookEdit Edit, PaintedLook Preview, bool IsWorn);

/// A house's tile in the template gallery: the house and its look's paint.
public sealed record HouseTilePaint(SpaceHouse House, SpacePaint Paint);

/// A palette's tile in the palette picker: the palette and its drawn Background and Accent fills.
public sealed record PaletteTilePaint(SpacePalette Palette, DrawnFill Background, DrawnFill Accent);

/// A folder's surface as every platform draws it: how strongly its tint draws, <see cref="FillOpacity"/>; the
/// opaque color that leaves for a folder inside it to lie over, <see cref="Composite"/>, which is the color
/// behind it, or none, where it shows no fill; and the tone its <see cref="Text"/> reads in.
public sealed record FolderSurfacePaint(double FillOpacity, BrandColor? Composite, SpaceTextTone Text);

/// What a folder is inked in: its <see cref="Title"/> where the person tints titles, which an icon-only symbol
/// follows; the tone of the <see cref="Glyph"/> on its drawn face; and how strongly the white highlight lies
/// over that face, <see cref="FaceHighlight"/>.
public sealed record FolderInkPaint(BrandColor Title, SpaceTextTone Glyph, double FaceHighlight);

#endregion

#region Answers

/// What the appearance editor and Crest Studio show for a Space's look: which house and palette
/// it wears, the starting look it resets to, whether its crest follows the Space's colors,
/// whether its sidebar draws a pattern, and each crest layer's swatch and captions.
/// `WornPattern` is the sidebar pattern its tile shows chosen.
/// `StartingCharge` is the figure the starting look's crest draws, or null without a starting look.
/// `Steps` are Crest Studio's steps, each with what the look has chosen there, and `Galleries` are the parts
/// the step asked for picks, ready to draw, or none where no step was.
public sealed record LookChoicesAnswer(SpaceHouse? WornHouse, SpacePalette? WornPalette, SpaceBranding? StartingLook,
    bool CrestFollowsSpace, bool ShowsPattern, IReadOnlyList<CrestLayerPaint> CrestLayers, SpaceBannerPattern WornPattern,
    CrestCharge? StartingCharge, IReadOnlyList<CrestStepSummary> Steps, IReadOnlyList<CrestPartGallery> Galleries);

/// What every house and palette tile draws, in picker order.
public sealed record LookTilesAnswer(IReadOnlyList<HouseTilePaint> Houses, IReadOnlyList<PaletteTilePaint> Palettes);

/// The crest of every house as a look would wear it, in picker order.
public sealed record LookStarterCrestsAnswer(IReadOnlyList<StarterCrestTile> Crests);

/// One Space of a workspace as a dark window that dims Space colors draws it: its look with
/// its colors dimmed and its readability fade eased out as far, and that look's paint.
public sealed record DimmedSpace(Guid SpaceId, PaintedLook Shown);

/// Every Space of a workspace, in its order, as a dark window draws it with its colors
/// dimmed as far as this device asks: with no dimming, each
/// Space's look and paint as chosen.
public sealed record DimmedSpacesAnswer(IReadOnlyList<DimmedSpace> Spaces);

/// The room setup's window sits in, as the Mac's `BrowserSetupPaperRoom`: the look's
/// Background softened toward parchment, which a light window draws, and toward slate, which a dark
/// one draws, each running along a line the way the Background does.
public sealed record SetupRoomPaint(DrawnFill OverParchment, DrawnFill OverSlate);

/// The colors a favicon is seen in: <see cref="Ring"/> is the color a pinned tab rings in, the
/// page's theme color when it is distinctive and otherwise the icon's own primary color, or none
/// when neither is known; <see cref="Prominent"/> are the icon's colors that each cover at least a
/// tenth of it, the one covering most first, which <see cref="PinnedIconPlate"/> reads, or none for
/// an icon with nothing drawn.
public sealed record FaviconPalette(TabIconAccent? Ring, IReadOnlyList<TabIconAccent> Prominent);

#endregion
