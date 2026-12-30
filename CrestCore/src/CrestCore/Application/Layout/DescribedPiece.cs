using CrestCore.Contracts;

namespace CrestCore.Application;

/// A piece as its settings are described: the layout that holds it, how the
/// editor stands every piece of it, how Crest looks on this device and what that
/// device starts with, what an edit needs and the button picked in it. It
/// describes what is set of any piece, and makes the rows its component
/// describes of its own.
internal sealed record DescribedPiece(LayoutPiece Piece, DeviceLayout Layout, IReadOnlyList<StandingPiece> Standing, DeviceAppearance Appearance,
    DevicePlatform Platform, LayoutEditFacts Facts, Guid? Button) {
    #region Static Variables

    /// The most rows of cells a size shows; a larger piece takes more by its
    /// grabber.
    private const int MostRowCells = 6;

    #endregion

    #region Variables

    /// How the piece stands where the editor draws it, or null where it has no
    /// room there.
    private StandingPiece? Stood { get; } = Standing.FirstOrDefault(piece => piece.Id == Piece.Id && !piece.IsFolded);

    /// The units it may take where it stands, or null where it takes none.
    private LayoutSpan? Span => Stood?.Resizing.Span;

    /// How the widgets show: as the person picked, or as the device starts.
    internal WidgetLook WidgetLook => Appearance.WidgetLook ?? Platform.StandardWidgetLook;

    internal bool StandsInColumn => Stood?.Form == LayoutForm.Column;
    internal bool StandsInRail => Stood?.Form.IsRail == true;
    internal bool StandsInBar => Stood is { Form.IsAcross: true, InSide: false };
    internal bool StandsInTopBar => StandsInBar && Layout.Region(LayoutEdge.Top).Items
        .Concat(Layout.Corners.Where(corner => corner.Corner.Bar == LayoutEdge.Top).SelectMany(corner => corner.Items))
        .SelectMany(item => item.Pieces()).Any(piece => piece.Id == Piece.Id);
    internal bool StandsAcross => Stood?.Form.IsAcross == true;
    internal bool SharesBar => Stood?.SharesBar == true;

    /// How it stands and how wide, or null where it has no room.
    internal (LayoutForm Form, double Width)? Room => Stood is { } stood ? (stood.Form, stood.Frame.Width) : null;

    /// Whether its size is one a person chooses. Pins may hold its least up
    /// to its most; it still shows, to say so.
    private bool HasUnits => Span is { } span && (span.Maximum > span.Minimum || Piece.Kind.Role.HoldsPins);

    /// Whether a person arranges the window by touch.
    private bool ByTouch => Platform.LayoutSizes.SizesByContent;

    /// The units it reads as: a control's columns, the size it stands at where
    /// it holds pins, which pins past its size raise, or where nobody sized it
    /// by touch, and its own otherwise.
    private int ShownUnits {
        get {
            if (Piece.Component.ControlColumns is { } columns) return columns;
            if (Stood is not { } stood) return Piece.Units;
            if (ByTouch && !Piece.IsSized && Span is { } span)
                return Math.Clamp((int)Math.Round(Units(stood), MidpointRounding.AwayFromZero), span.Minimum, span.Maximum);
            return Piece.Kind.Role.HoldsPins ? StandingUnits(stood) : Piece.Units;
        }
    }

    #endregion

    #region Actions - Describing

    internal LayoutPieceDescription Description() {
        IEnumerable<LayoutPieceRow> rows = [.. Size(), .. Growing(), .. Spanning(), .. Sharing(), .. Piece.Component.Settings(this)];
        return new([.. rows.Where(row => !ByTouch || row.Setting.ShowsByTouch)], PinsHeld());
    }

    /// Its size where it may take another: down a wide side its columns by
    /// its rows, and anywhere else its length.
    private IEnumerable<LayoutPieceRow> Size() {
        if (Stood is not { } stood) yield break;
        var units = ShownUnits;
        // Another Space's pins may ask more than the size it stands at.
        LayoutUnitRange? rows = HasUnits && !StandsAcross ? new(Math.Min(Span!.Minimum, Math.Max(1, units)), Span.Maximum) : null;
        if (!StandsInColumn) {
            if (!HasUnits) yield break;
            var run = new LayoutUnitRange(Span!.Minimum, Span.Maximum);
            yield return new(LayoutPieceSetting.Size, new LayoutSizeControl(run, new(1, 1),
                Piece.Grows ? run.Most : Math.Min(units, run.Most), 1, StandsAcross ? run : null, rows,
                StandsAcross ? units : null, StandsAcross ? null : units, Piece.Grows, IsRun: true));
            yield break;
        }
        var columns = stood.Resizing is { LeastColumns: { } least, MostColumns: { } most } ? new LayoutUnitRange(least, most) : null;
        if (rows is null && columns is null) yield break;
        var down = rows is null ? new(1, 1) : new LayoutUnitRange(rows.Least, Math.Min(rows.Most, MostRowCells));
        yield return new(LayoutPieceSetting.Size, new LayoutSizeControl(columns ?? new(stood.Columns, stood.Columns), down,
            stood.Columns, Piece.Grows ? down.Most : Math.Min(units, down.Most), columns, rows,
            stood.Columns, rows is null ? null : units, rows is not null && Piece.Grows, IsRun: false));
    }

    private IEnumerable<LayoutPieceRow> Growing() {
        if (Stood is { } stood && Span is { Grows: true } span)
            yield return Switch(LayoutPieceSetting.Grows, Piece.Grows,
                Sized(Piece.Grows ? Math.Clamp((int)Math.Floor(Units(stood)), span.Minimum, span.Maximum) : Piece.Units, !Piece.Grows));
    }

    /// In a two-row bar, whether a piece with a form that tall takes both
    /// rows, beside the others.
    private IEnumerable<LayoutPieceRow> Spanning() {
        if (!Piece.Component.MaySpanBarRows) yield break;
        var bar = Layout.Regions.FirstOrDefault(region => !region.Edge.IsSide
            && region.Items.OfType<LayoutRow>().Any(row => row.Items.Any(item => item.Id == Piece.Id)));
        if (bar?.Items.OfType<LayoutRow>().Count() != LayoutEdge.MaximumBarRows) yield break;
        var startsWithWindowButtons =
            bar.Items[0] is LayoutRow { Items: [var lead, ..] } && lead.Pieces().FirstOrDefault()?.Kind == LayoutPieceKind.WindowButtons;
        yield return Switch(startsWithWindowButtons ? LayoutPieceSetting.SpansRowsPastWindowButtons : LayoutPieceSetting.SpansRows,
            Piece.SpansBarRows, new SpanLayoutBarRows(Piece.Id, !Piece.SpansBarRows));
    }

    /// Down a wide side, how the piece splits what the side leaves with the
    /// one other that grows there on a line of its own, since pieces side by
    /// side grow as one.
    private IEnumerable<LayoutPieceRow> Sharing() {
        if (!StandsInColumn || !Piece.Component.GrowsDown(inRail: false)) yield break;
        var others = Layout.Regions.First(region => region.Items.Any(item => item.Id == Piece.Id)).Items.OfType<LayoutPiece>()
            .Where(piece => piece.Id != Piece.Id && piece.Component.GrowsDown(inRail: false)
                && Standing.FirstOrDefault(stood => stood.Id == piece.Id)?.Frame.Y != Stood?.Frame.Y).ToList();
        if (others is not [var other]) yield break;
        var share = LayoutShare.All.FirstOrDefault(share => share.Weight == Piece.Weight && share.OtherWeight == other.Weight) ?? LayoutShare.Half;
        yield return new(LayoutPieceSetting.Share, new LayoutChoiceControl(
            Options(LayoutShare.All, share, each => new SettingsLiteralText(each.Title), each => [Change(new ShareLayoutRoom(Piece.Id, other.Id, each))]),
            Beside: other.Kind));
    }

    /// How many pins it has room for, but where it grows, as it holds them all.
    private LayoutPinsHeld? PinsHeld() {
        if (Piece.Grows || Stood is not { } stood || stood.Resizing.PinsHeld is not { } held) return null;
        return new(held, held < TabPlacement.PinnedCapacity && Span is { } span
            && ((stood.Resizing is { LeastColumns: not null, MostColumns: { } most } ? most : 0) > stood.Columns || span.Maximum > ShownUnits));
    }

    #endregion

    #region Actions - Measuring

    /// How many units, a part of one included, the piece stands at along its
    /// run.
    private static double Units(StandingPiece stood) {
        var (length, resizing) = (stood.Form.IsAcross ? stood.Frame.Width : stood.Frame.Height, stood.Resizing);
        return (length - resizing.Margin + resizing.Gap) / resizing.Pitch;
    }

    /// The units it stands at: its size, or more where the pins it holds take
    /// more, and no more than a Space has pins for, which its size may ask
    /// once its rows hold more.
    private int StandingUnits(StandingPiece stood) {
        var stands = Math.Max(Piece.Units, (int)Math.Round(Units(stood), MidpointRounding.AwayFromZero));
        return Span is { } span ? Math.Min(stands, Math.Max(span.Maximum, 1)) : stands;
    }

    /// The edit that sizes it as `units` and `grows` say, and nothing else of
    /// it.
    private SizeLayoutPiece Sized(int units, bool grows) => new(Piece.Id, units, grows, Piece.Breadth, Piece.Lead);

    #endregion

    #region Actions - Making Rows

    /// `edit` made to the layout described.
    private ChangeDeviceLayout Change(LayoutEdit edit) => new(edit, Facts, Layout.Revision);

    internal LayoutPieceRow Switch(LayoutPieceSetting setting, bool isOn, LayoutEdit toggle) => new(setting, Switch(isOn, toggle));

    internal LayoutSwitchControl Switch(bool isOn, LayoutEdit toggle) => new(isOn, [Change(toggle)]);

    internal LayoutPieceRow Switch(LayoutPieceSetting setting, AppearanceSwitch choice) =>
        new(setting, new LayoutSwitchControl(choice.IsOn(Appearance), [new SetAppearanceSwitch(choice, !choice.IsOn(Appearance))]));

    internal LayoutPieceRow Number(LayoutPieceSetting setting, AppearanceNumber number) => new(setting, Amount(setting, number));

    internal LayoutNumberControl Amount(LayoutPieceSetting setting, AppearanceNumber number) => new(setting, number, number.Value(Appearance));

    /// `choices` side by side, `chosen` the one it has.
    internal static LayoutPieceRow Choice<T>(LayoutPieceSetting setting, IReadOnlyList<T> choices, T chosen, Func<T, SettingsText> title,
        Func<T, Intent> choose) where T : class =>
        new(setting, new LayoutChoiceControl(Options(choices, chosen, title, choice => [choose(choice)])));

    internal static IReadOnlyList<LayoutPieceOption> Options<T>(IReadOnlyList<T> choices, T chosen, Func<T, SettingsText> title,
        Func<T, IReadOnlyList<Intent>> choose) where T : class =>
        [.. choices.Select(choice => new LayoutPieceOption(title(choice), ReferenceEquals(choice, chosen), choose(choice)))];

    /// How large the piece draws the Spaces' icons.
    internal LayoutPieceRow IconSize() =>
        Choice(LayoutPieceSetting.IconSize, LayoutIconSize.All, Piece.IconSize ?? LayoutIconSize.Standard,
            size => new SettingsLayoutIconSizeText(size), size => Change(new SizeLayoutIcons(Piece.Id, size)));

    /// How many pins a row holds. A piece that holds fewer than its pins need
    /// takes the rows they need with it, as far as its side lets it.
    internal LayoutPieceRow PinsPerRow() {
        IReadOnlyList<Intent> Least(PinLayout layout) => !Piece.Grows && Span is { } span && Piece.Units < span.Minimum
            ? [Change(Sized(span.Minimum, grows: false)) with { Facts = Facts with { PinRows = Facts.PinRows with { Requested = layout.PreferredColumns } } }]
            : [];
        return new(LayoutPieceSetting.PinsPerRow, new LayoutChoiceControl(
            Options(PinLayout.All, Appearance.PinLayout,
                layout => layout.PreferredColumns == 0
                    ? new SettingsLabelText(SettingsLabel.Auto) : new SettingsNumberText(layout.PreferredColumns, NumberTextStyle.Integer),
                layout => [new ChoosePinLayout(layout), .. Least(layout)]),
            new SettingsPinLayoutText(Appearance.PinLayout)));
    }

    #endregion
}
