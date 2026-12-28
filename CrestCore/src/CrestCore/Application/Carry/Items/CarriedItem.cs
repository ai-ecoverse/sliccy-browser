namespace CrestCore.Contracts;

/// The row a carry lifted: a tab, a folder, or a split shown as one row. Each
/// says what it may land in and around when it is lifted alone; a lift of a
/// selection follows the selection's rules instead.
[ContractUnion]
public abstract record CarriedItem {
    #region Variables

    /// A tab layout opens a slot for the row and leaves it out where it
    /// left.
    internal virtual bool TakesTileSlot => false;

    /// The rows inside it ride along with it.
    internal virtual bool CarriesContents => false;

    /// Lifted alone, it passes the rows of a list where the pointer is,
    /// however tall it is drawn, rather than by its moving edge.
    internal virtual bool PassesByPointer => false;

    /// It nests a level deeper in a list for each indent the pointer moves
    /// past where it was grabbed, and no deeper.
    internal virtual bool NestsByIndent => false;

    #endregion

    #region Abstract Methods

    /// The row it shows as.
    internal abstract CarryRowId Row { get; }

    /// A tab takes the shape of what it aims at; anything else keeps its own.
    internal abstract bool MorphsIntoTarget { get; }

    /// Whether the row, lifted alone, may land in `section`.
    internal abstract bool AcceptedAloneBy(CarrySection section);

    /// Whether the row, lifted alone, may make a folder or split around the
    /// tab `tabId`.
    internal abstract bool FoldsAroundAlone(Guid tabId);

    /// Whether the row, lifted alone, may join the page's cards, which show
    /// the Space it was lifted from when `sameSpace`.
    internal abstract bool JoinsCardsAlone(bool sameSpace);

    #endregion
}
