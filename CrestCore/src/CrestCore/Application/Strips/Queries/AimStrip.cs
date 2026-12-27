using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where an item carried along the strip `Scene` measures would land with the
/// pointer at `Pointer`, which holds the item `Grab` from its middle. `Lifted`
/// is the place the item has in the strip, or null for one with none, and
/// `BroughtIn` whether it was picked up outside the strip, as an action from
/// the list of every action is, on top already or not. `Previous` is the place
/// the last answer gave, null as the carry begins. Nothing changes, so a
/// platform asks as the pointer moves, and sends the change that places,
/// moves or removes the item once it is let go.
public sealed record AimStrip(StripScene Scene, int? Lifted, bool BroughtIn, CarryPoint Pointer, CarryPoint Grab, int? Previous)
    : Query<StripAim> {
    #region Actions - Answering

    internal override StripAim Answer(CrestApp app) {
        int held = Scene.Kind.Held(Scene, app);
        return Scene.ReadsRightToLeft
            ? new StripPass(Scene.Reflected(), held, Lifted, BroughtIn, Pointer.Reflected(), Grab.Reflected(), Previous).Aim().Reflected()
            : new StripPass(Scene, held, Lifted, BroughtIn, Pointer, Grab, Previous).Aim();
    }

    #endregion
}
