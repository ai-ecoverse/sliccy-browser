namespace CrestCore.Contracts;

/// Text the Crest Studio shows for a layer's swatch and its enabling hint, a
/// gallery's tile and what a step has chosen, which each platform resolves in the person's language: Swift receives a
/// localized `String` and the desktop interface an English `string`.
[ContractUnion(ResolvesToText = true)]
public abstract record StudioText {
    #region Variables

    /// The English wording this text resolves to.
    internal abstract string Text { get; }

    #endregion
}

#region Words

/// A crest layer's name on the stage, `CrestLayer.Title`.
[LocalizedSource(nameof(CrestLayer.Title))]
public sealed record CrestLayerTitleText(CrestLayer Layer) : StudioText {
    internal override string Text => Layer.Title;
}

/// What to do to draw a crest layer, `CrestLayer.EnablingHint`.
[LocalizedSource(nameof(CrestLayer.EnablingHint))]
public sealed record CrestLayerHintText(CrestLayer Layer) : StudioText {
    internal override string Text => Layer.EnablingHint ?? "";
}

/// A Studio caption for a plain-symbol icon, `StudioLabel.Title`.
public sealed record StudioLabelText(StudioLabel Label) : StudioText {
    internal override string Text => Label.Title;
}

/// A crest's shape, `CrestBackplate.Title`.
public sealed record CrestShapeText(CrestBackplate Shape) : StudioText {
    internal override string Text => Shape.Title;
}

/// How a crest's field is divided, `CrestFieldDivision.Title`.
public sealed record CrestFieldText(CrestFieldDivision Field) : StudioText {
    internal override string Text => Field.Title;
}

/// A crest's band, `CrestOrdinary.Title`.
public sealed record CrestBandText(CrestOrdinary Band) : StudioText {
    internal override string Text => Band.Title;
}

/// A heraldic figure, `CrestSymbol.Title`.
public sealed record CrestEmblemText(CrestSymbol Symbol) : StudioText {
    internal override string Text => Symbol.Title;
}

/// What an emblem is drawn from, `CrestChargeKind.Title`.
public sealed record CrestEmblemSourceText(CrestChargeKind Source) : StudioText {
    internal override string Text => Source.Title;
}

/// How a crest's figures stand, `CrestChargeLayout.Title`.
public sealed record CrestArrangementText(CrestChargeLayout Arrangement) : StudioText {
    internal override string Text => Arrangement.Title;
}

/// A crest's border, `CrestTrim.Title`.
public sealed record CrestBorderText(CrestTrim Border) : StudioText {
    internal override string Text => Border.Title;
}

/// How a crest is finished, `CrestFinishChoice.Title`.
public sealed record CrestFinishText(CrestFinishChoice Finish) : StudioText {
    internal override string Text => Finish.Title;
}

/// What a Space's icon is drawn as, `SpaceIconStyle.Title`.
public sealed record SpaceIconStyleText(SpaceIconStyle Style) : StudioText {
    internal override string Text => Style.Title;
}

#endregion
