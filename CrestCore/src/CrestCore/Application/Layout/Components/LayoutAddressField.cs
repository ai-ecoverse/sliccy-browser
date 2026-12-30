using CrestCore.Contracts;

namespace CrestCore.Application;

/// The address field: a field as tall as a row's fields, wide enough for
/// the buttons it holds beyond its least width. It holds buttons at its two
/// ends, each a command the layout doesn't place elsewhere, each
/// kept at its edge or shown over the address on hover. Down a rail it is a
/// button that shows none of them.
internal sealed class LayoutAddressField(LayoutPiece piece) : LayoutComponent(piece) {
    #region Static Variables

    /// The most buttons a field holds.
    public const int MostHeld = 6;

    /// The fewest cells it takes across a bar where a person sizes it by touch,
    /// each a button wide.
    private const int LeastTouchCells = 3;

    #endregion

    #region Variables

    /// The buttons it holds, in order: those at its start from the edge in,
    /// then those at its end from the address out.
    private IReadOnlyList<LayoutHeldButton> Held => Piece.Holds ?? [];

    /// The Site Controls the field holds at its end while a page's prompts
    /// ask from it, as where the layout's own stand in a bar that hides,
    /// unless it holds its own.
    public override LayoutHeldButton? AskingSiteControls =>
        HoldsSiteControls
            ? null : new(LayoutFixedIds.Asking(Piece.Id), BrowserCommand.ShowSiteControls, Leads: false, ShowsOnHover: false);

    private bool HoldsSiteControls => Held.Any(held => held.Command.Button?.View.AsksForSite == true);

    /// By touch its cells are wider, so it goes down to fewer.
    public override LayoutSpan? AcrossSpan => Piece.IsSized && Kind.Bar is { } bar ? bar with { Minimum = LeastTouchCells } : Kind.Bar;

    /// The least width, widened for each button it holds in view beyond the
    /// first, in whole designed columns.
    public override double LeastWidth {
        get {
            var kept = Held.Count(held => !held.ShowsOnHover);
            if (kept <= 1) return Kind.MinimumWidth;
            var grid = LayoutColumns.Designed;
            var columns = grid.Reaching(Kind.MinimumWidth + (kept - 1) * HeldButtonReach);
            return columns * grid.Sizes.DesignedColumn + (columns - 1) * grid.Gap;
        }
    }

    #endregion

    #region Actions - Held Buttons

    /// The field holding today's buttons at its end where it names none of
    /// its own: Copy Page Link where `showsCopyLink`, then the Site Controls,
    /// each unless the layout places one of its own.
    public override LayoutPiece Named(IReadOnlySet<LayoutPart> placed, bool showsCopyLink) {
        if (Piece.Holds is not null) return Piece;
        List<LayoutHeldButton> holds = [];
        if (showsCopyLink && !placed.Contains(LayoutPart.Of(BrowserCommand.CopyPageLink))) holds.Add(Todays(BrowserCommand.CopyPageLink));
        if (!placed.Contains(LayoutPart.Of(BrowserCommand.ShowSiteControls))) holds.Add(Todays(BrowserCommand.ShowSiteControls));
        return Piece with { Holds = holds };
    }

    /// Today's button that runs `command` at the field's end, the same each
    /// time it is named, so an edit made to it stays attached to it.
    private LayoutHeldButton Todays(BrowserCommand command) =>
        new(LayoutFixedIds.Held(Piece.Id, command), command, Leads: false, ShowsOnHover: false);

    /// A command that may stand in a layout and this one places nowhere,
    /// standing or held, while the field has room for another.
    public override bool Takes(BrowserCommand command, DeviceLayout layout) =>
        Held.Count < MostHeld && command.Button is not null && layout.Button(command) is null;

    /// The field holding `held` at the end it leads from, `index` places in
    /// among the buttons there: at its start counted from the edge, at its
    /// end from the address. Past them it goes last at its start, or last at
    /// its end.
    public override LayoutPiece Holding(LayoutHeldButton held, int index) {
        var holds = Held.ToList();
        var end = holds.Select((button, at) => (button, at)).Where(entry => entry.button.Leads == held.Leads).Select(entry => entry.at).ToList();
        var at = index >= 0 && index < end.Count ? end[index] : end.Count > 0 ? end[^1] + 1 : held.Leads ? 0 : holds.Count;
        holds.Insert(at, held);
        return Piece with { Holds = holds };
    }

    /// The field with its button `id` at its start when `leads`, or else at
    /// its end, floating over the address when `showsOnHover`. One moved to
    /// the field's other end goes nearest the address: after the last at its
    /// start, or before the first at its end.
    public override LayoutPiece Setting(Guid id, bool leads, bool showsOnHover) {
        if (Held.FirstOrDefault(button => button.Id == id) is not { } held) return Piece;
        var set = held with { Leads = leads, ShowsOnHover = showsOnHover };
        if (held.Leads == leads) return Piece with { Holds = [.. Held.Select(button => button.Id == id ? set : button)] };
        var holds = Held.Where(button => button.Id != id).ToList();
        var trailing = holds.FindIndex(button => !button.Leads);
        holds.Insert(leads ? holds.FindLastIndex(button => button.Leads) + 1 : trailing >= 0 ? trailing : holds.Count, set);
        return Piece with { Holds = holds };
    }

    public override LayoutPiece Hiding(Guid id, bool hides) => Piece with {
        Holds = [.. Held.Select(button => button.Id == id ? button with { Hides = hides && LayoutActionCell.MayHide(button.Command) } : button)]
    };

    public override LayoutPiece Without(Guid id) => Piece with { Holds = [.. Held.Where(button => button.Id != id)] };

    /// A field asks through the button it holds for it, as today's does, and
    /// down a rail it shows none.
    public override bool AsksForSite(bool inRail) => !inRail && (Piece.Holds is null || HoldsSiteControls);

    /// No more than `MostHeld`, each one no other names, that may stand in a
    /// layout and hides only where it may. Down a rail the field is a button
    /// that shows none, so they count as placed nowhere there.
    internal override LayoutProblem? HeldProblem(LayoutPlace place, List<LayoutPart> parts, HashSet<Guid> identities) {
        if (Held.Count > MostHeld) return LayoutProblem.TooManyPieces;
        foreach (var held in Held) {
            if (!identities.Add(held.Id)) return LayoutProblem.RepeatedIdentity;
            if (held.Command.Button is null || (held.Hides && !LayoutActionCell.MayHide(held.Command))) return LayoutProblem.NoForm;
            if (!place.InRail) parts.Add(LayoutPart.Of(held.Command));
        }
        return null;
    }

    #endregion

    #region Actions - Settings

    /// The buttons it holds at each end, then what it shows and how it looks.
    /// Down a rail it is a button, with none of these.
    public override IEnumerable<LayoutPieceRow> Settings(DescribedPiece piece) {
        if (piece.StandsInRail) yield break;
        yield return new(LayoutPieceSetting.ButtonsAtStart, HeldAt(leads: true));
        yield return new(LayoutPieceSetting.ButtonsAtEnd, HeldAt(leads: false));
        yield return DescribedPiece.Choice(LayoutPieceSetting.AddressDisplay, AddressDisplay.All, piece.Appearance.Address.Display,
            display => new SettingsAddressDisplayText(display), display => new ChooseAddressDisplay(display));
        if (piece.StandsInTopBar)
            yield return DescribedPiece.Choice(LayoutPieceSetting.AddressAlignment, [SettingsLabel.Left, SettingsLabel.Centered],
                piece.Appearance.Address.AlignsLeft ? SettingsLabel.Left : SettingsLabel.Centered,
                label => new SettingsLabelText(label), label => new SetAppearanceSwitch(AppearanceSwitch.AlignsAddressLeft, IsOn: label == SettingsLabel.Left));
        yield return piece.Number(LayoutPieceSetting.AddressFill, AppearanceNumber.AddressFill);
        yield return piece.Number(LayoutPieceSetting.AddressBorder, AppearanceNumber.AddressBorder);
        yield return piece.Switch(LayoutPieceSetting.UsesAccentWhenEditing, AppearanceSwitch.UsesAccentWhenEditing);
        yield return piece.Switch(LayoutPieceSetting.AnimatesIntoCommandPalette, AppearanceSwitch.AnimatesIntoCommandPalette);
        // Only a field along the window's top or bottom has room for the
        // palette beside it.
        if (piece.StandsInBar) {
            yield return PalettePlace(LayoutPieceSetting.NewTabPalette, piece, AppearanceSwitch.OpensNewTabAtField, centers: false);
            yield return PalettePlace(LayoutPieceSetting.AddressPalette, piece, AppearanceSwitch.OpensAddressCentered, centers: true);
        }
        yield return piece.Switch(LayoutPieceSetting.TintsPalette, AppearanceSwitch.TintsPaletteWithSpaceAccent);
    }

    /// Where a palette opens: over the window's middle or at the field,
    /// `choice` standing for the middle where it `centers`.
    private static LayoutPieceRow PalettePlace(LayoutPieceSetting setting, DescribedPiece piece, AppearanceSwitch choice, bool centers) =>
        new(setting, new LayoutChoiceControl([
            new(new SettingsLabelText(SettingsLabel.Centered), choice.IsOn(piece.Appearance) == centers, [new SetAppearanceSwitch(choice, centers)]),
            new(new SettingsLabelText(SettingsLabel.AtTheField), choice.IsOn(piece.Appearance) != centers, [new SetAppearanceSwitch(choice, !centers)])
        ]));

    private LayoutFieldButtonsControl HeldAt(bool leads) => new(leads, [.. Held.Where(held => held.Leads == leads)]);

    #endregion
}
