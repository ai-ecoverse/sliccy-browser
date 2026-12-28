using CrestCore.Application;

namespace CrestCore.Contracts;

/// Shows the extensions `ExtensionIds` names among Site Controls' tiles in
/// this order, as a person who dragged one along a page's tiles left them.
/// Each takes a place one of them held among the extensions the page does
/// not show; one never ordered before goes after the rest.
public sealed record ArrangeSiteControlExtensions(IReadOnlyList<string> ExtensionIds) : DevicePreferenceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) =>
        device.ReviseSiteControlExtensionOrder(turn.Changes, order => order.Arranging(ExtensionIds));

    #endregion
}
