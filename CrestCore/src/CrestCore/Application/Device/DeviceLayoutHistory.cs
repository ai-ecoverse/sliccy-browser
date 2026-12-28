using CrestCore.Contracts;

namespace CrestCore.Application;

/// The changes made to the window's layout while the app runs: each the
/// layout it replaced and the settings it followed then.
internal sealed class DeviceLayoutHistory : LayoutChangeHistory<DeviceLayoutHistory.Step> {
    #region Types

    /// How the layout stood before a change: the layout windows showed, and
    /// the settings an untouched one follows, which turning the layout round
    /// or resetting it changes too: whether the person kept the sidebar on
    /// the window's right, and where the address bar stood. `Look` is the
    /// look the change gave the tabs and widgets, and null where it left them
    /// alone.
    internal sealed record Step(DeviceLayout Layout, bool SidebarOnRight, AddressBarPlacement AddressBarPlacement, LookChange? Look = null);

    /// How the tabs and widgets looked before a change and how it left them.
    internal sealed record LookChange(LayoutLook Before, LayoutLook After) {
        #region Actions - Taking back

        /// `now` with what the change altered as it was before. What it left
        /// alone stays as the person has it since.
        internal LayoutLook TakenBack(LayoutLook now) => new(
            Before.OpenTabs == After.OpenTabs ? now.OpenTabs : Before.OpenTabs,
            Before.Pins == After.Pins ? now.Pins : Before.Pins,
            Before.Widgets == After.Widgets ? now.Widgets : Before.Widgets);

        #endregion
    }

    #endregion

    #region Actions - Recording

    /// Turns every step round, as Settings turned the layout, so what Undo
    /// puts back stands on the side the sidebar is on now.
    internal void TurnRound() =>
        Revise(step => step with { Layout = step.Layout.Mirrored(), SidebarOnRight = !step.SidebarOnRight });

    /// A step that leaves looks alone is answered by one that does too.
    protected override Step Answer(Step step, Step shown) =>
        shown with { Look = shown.Look is { Before: var now } && step.Look is { } change ? new(now, change.TakenBack(now)) : null };

    #endregion
}
