using CrestCore.Contracts;

namespace CrestCore.Application;

/// Where a platform's windows stand their own close, minimize and zoom
/// buttons, and what that asks of a layout: which kinds of piece it may
/// hold and which it keeps, which of them leads the window's top edge, and where that piece may
/// stand. A platform names its rule (`DevicePlatform.WindowButtons`), so
/// nothing else asks which platform it lays out for.
internal abstract class WindowButtonsRule {
    #region Static Variables

    /// The Mac's rule: the buttons are a piece of the layout.
    public static readonly WindowButtonsRule Leading = new LeadingWindowButtons();

    /// Windows' rule: the buttons keep the window's top right corner,
    /// outside the layout.
    public static readonly WindowButtonsRule Caption = new CaptionWindowButtons();

    /// iPhone and iPad's rule: the system stands the buttons, outside the
    /// layout.
    public static readonly WindowButtonsRule System = new SystemWindowButtons();

    #endregion

    #region Abstract Methods

    /// The kind of piece that starts the window's top edge in every layout
    /// Crest makes, or null where nothing has to lead it.
    public abstract LayoutPieceKind? Lead { get; }

    /// Whether the sidebar's own button stands at its foot in today's chrome,
    /// as it does where the window's buttons aren't beside it at the head.
    public abstract bool TogglesSidebarAtFoot { get; }

    /// How much of the window's width the buttons take from whatever reaches
    /// the window's top right corner, or nothing where they are a piece.
    public abstract double CornerWidth { get; }

    /// Whether a layout may hold a piece of `kind`.
    public abstract bool Offers(LayoutPieceKind kind);

    /// The rule `layout` breaks in where it stands the window's buttons, or
    /// null. Every other rule of the layout has held by now.
    public abstract LayoutProblem? Problem(DeviceLayout layout);

    /// The corners `regions`, a layout Crest makes, give away from their
    /// sides.
    public abstract IReadOnlyList<LayoutCornerRegion> Corners(IReadOnlyList<LayoutRegion> regions);

    /// How the buttons stand in the window `pass` lays out, or null where the
    /// layout's own piece stands for them or the window shows none.
    public abstract WindowButtonsPlacement? Stand(WindowLayoutPass pass);

    #endregion

    #region Virtual Methods

    /// How much of a top bar beside the buttons stays clear, so there is
    /// always somewhere to drag the window by, however far the bar's pieces
    /// grow. Nothing where the bar keeps room for that itself.
    public virtual double GrabWidth => 0;

    /// Whether the buttons stand in a title bar across the window's top,
    /// which a person hides or keeps whatever layout they pick.
    public virtual bool HasTitleBar => false;

    /// Whether the system moves the window by its top edge whatever stands
    /// there, so nothing but a row of buttons may reach it.
    public virtual bool MovesWindowByTop => true;

    /// Whether every layout keeps a piece of `kind`, so a person can't take
    /// it out.
    public virtual bool Keeps(LayoutPieceKind kind) => kind.IsRequired && Offers(kind);

    #endregion
}
