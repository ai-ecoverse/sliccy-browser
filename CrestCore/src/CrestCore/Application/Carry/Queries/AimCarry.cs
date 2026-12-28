using CrestCore.Application;

namespace CrestCore.Contracts;

/// Where a carried row aims, and how the rows make room for it, once the
/// pointer stands at `Pointer` over what `Scene` measures: the row `Lift`
/// names, lifted in a window of a workspace. With no `Previous` the lift
/// begins, holding the row where it stood; otherwise the carry steps on from
/// the state the last step answered, after the content under the pointer
/// scrolled when `ContentMoved`, and once it `Rests`, held still there for a
/// moment. Nothing changes, so a platform asks on every move and again once
/// the pointer rests, and only measures, times the pointer, recognizes the
/// gesture and draws what this answers. A window that reads right to left is
/// turned round first and the answer turned back, so no rule of a carry knows
/// which way it reads. The session decides what refuses the landing it aims
/// at.
public sealed record AimCarry(Guid WorkspaceId, Guid WindowId, CarryLift Lift, CarryScene Scene, CarryPoint Pointer,
    bool ContentMoved, bool Rests, CarryState? Previous) : Query<CarryState> {
    #region Actions - Answering

    internal override CarryState Answer(CrestApp app) {
        Rejection? Refusal(SidebarLandingPlace place) => Device.Refusal(app.Device.Workspace(WorkspaceId),
            new PlaceSidebarLift(WorkspaceId, WindowId, Lift.SpaceId, Lift.Selection, place), app.Clock.Now, app.Pages);
        return Scene.ReadsRightToLeft
            ? new CarryPass(Lift, Scene.Reflected(), Previous?.Reflected(), Refusal).Step(Pointer.Reflected(), ContentMoved, Rests).Reflected()
            : new CarryPass(Lift, Scene, Previous, Refusal).Step(Pointer, ContentMoved, Rests);
    }

    #endregion
}
