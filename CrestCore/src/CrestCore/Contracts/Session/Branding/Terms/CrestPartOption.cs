namespace CrestCore.Contracts;

/// One part a crest can wear, by what it is part of: a shape, field, band, border or arrangement. Each
/// case names itself and dresses a crest in it.
[ContractUnion]
public abstract record CrestPartOption {
    #region Variables

    /// The part's own name, whatever the person reads.
    internal abstract string Name { get; }

    /// What its gallery calls the part.
    internal abstract StudioText Title { get; }

    #endregion

    #region Actions - Crests

    /// `crest` wearing this part.
    internal abstract SpaceCrest Dressing(SpaceCrest crest);

    #endregion
}

#region Parts

/// The shape a crest is drawn on.
public sealed record CrestShapeOption(CrestBackplate Shape) : CrestPartOption {
    internal override string Name => Shape.Name;

    internal override StudioText Title => new CrestShapeText(Shape);

    internal override SpaceCrest Dressing(SpaceCrest crest) => crest with { Backplate = Shape };
}

/// How a crest's field is divided.
public sealed record CrestFieldOption(CrestFieldDivision Field) : CrestPartOption {
    internal override string Name => Field.Name;

    internal override StudioText Title => new CrestFieldText(Field);

    internal override SpaceCrest Dressing(SpaceCrest crest) => crest with { FieldDivision = Field };
}

/// The band across a crest's field.
public sealed record CrestBandOption(CrestOrdinary Band) : CrestPartOption {
    internal override string Name => Band.Name;

    internal override StudioText Title => new CrestBandText(Band);

    internal override SpaceCrest Dressing(SpaceCrest crest) => crest with { Ordinary = Band };
}

/// The border around a crest.
public sealed record CrestBorderOption(CrestTrim Border) : CrestPartOption {
    internal override string Name => Border.Name;

    internal override StudioText Title => new CrestBorderText(Border);

    internal override SpaceCrest Dressing(SpaceCrest crest) => crest with { Trim = Border };
}

/// How many of its figure a crest draws, and how they stand.
public sealed record CrestArrangementOption(CrestChargeLayout Arrangement) : CrestPartOption {
    internal override string Name => Arrangement.Name;

    internal override StudioText Title => new CrestArrangementText(Arrangement);

    internal override SpaceCrest Dressing(SpaceCrest crest) => crest with { ChargeLayout = Arrangement };
}

#endregion
