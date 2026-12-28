using CrestCore.Application;

namespace CrestCore.Contracts;

/// How every piece of `Layout` stands in the editor of a window arranged by
/// touch, which `Facts` describe and which draws its pieces where `Editor`
/// says: what `StandLayout` answers for a pointer, but that the platform
/// measures the frames. Nothing changes, so an editor asks as it draws.
public sealed record StandTouchLayout(DeviceLayout Layout, TouchWindowFacts Facts, TouchEditorFacts Editor) : Query<StandingTouchLayout> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override StandingTouchLayout Answer(CrestApp app) =>
        new TouchEditedPieces(Layout, new TouchWindowPass(Layout, Facts).Run(), Facts, Editor).Stand();

    #endregion
}
