using CrestCore.Application;

namespace CrestCore.Contracts;

/// Puts every Look and Feel group back as a device starts with it, as Look
/// and Feel's Reset All does. Peek, picture in picture, the floating sidebar,
/// the Space manager's speed, the Library's layout and the open tabs' look,
/// which other settings and the Library offer, keep the person's choices.
/// Where Settings holds the window's layout, it goes back too.
public sealed record ResetDeviceAppearance() : DeviceAppearanceIntent {
    #region Actions - Device

    internal override void Apply(Device device, CoreTurn turn) {
        device.ResetLayoutWithSettings(turn.Changes);
        device.ReviseAppearance(turn.Changes,
            appearance => LookAndFeelGroup.All.Aggregate(appearance, (restored, group) => group.Restoring(restored)));
    }

    #endregion
}
