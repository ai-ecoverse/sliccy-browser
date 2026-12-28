using CrestCore.Contracts;

namespace CrestCore.Application;

/// How Crest looks on this device, which the device store keeps and never
/// syncs.
internal sealed partial class Device {
    #region Variables

    private DeviceAppearance appearance = DeviceAppearance.Default;

    internal DeviceAppearance Appearance {
        get {
            lock (gate) return appearance;
        }
    }

    #endregion

    #region Actions - Appearance intents

    /// Runs one appearance intent, publishing what it changed.
    public void Handle(DeviceAppearanceIntent intent, CoreTurn turn) => intent.Apply(this, turn);

    /// Keeps the appearance `revise` makes of the device's own, every number
    /// held to its range and step, and publishes it when it changed.
    internal void ReviseAppearance(ChangeFeed changes, Func<DeviceAppearance, DeviceAppearance> revise) {
        lock (gate) {
            var revised = revise(appearance).Bounded();
            if (revised.Equals(appearance)) return;
            var before = appearance;
            var shown = ShownLayout();
            appearance = revised;
            // A layout that names no buttons for its address field shows
            // today's, which follow the settings too.
            var layoutChanged = FollowSettingsInLayout(before) || !ShownLayout().Equals(shown);
            storage?.EnqueueDevice(Records());
            changes.Publish(new DeviceAppearanceChanged(appearance));
            if (layoutChanged) changes.Publish(LayoutChange());
        }
    }

    /// Carries the appearance `legacy` holds in place of the device's own,
    /// once, its numbers held to their ranges, and notes it as carried, held
    /// or not. Then forgets, once, a full widget look on a device that starts
    /// in another: earlier releases saved it with every other choice, before
    /// such a device offered the person a look to pick. The appearance and
    /// both markers are saved together, so a launch that could not save them
    /// does this again. A device that keeps no file carries nothing.
    internal void Adopt(AdoptDeviceAppearance legacy) {
        lock (gate) {
            if (storage is not { } target) return;
            bool carries = adopted.Add(DeviceAdoption.DeviceAppearance);
            bool forgetsLook = adopted.Add(DeviceAdoption.WidgetLook);
            if (!carries && !forgetsLook) return;
            var before = appearance;
            if (carries && legacy.Legacy is { } carried) appearance = carried.Bounded();
            if (forgetsLook && appearance.WidgetLook == WidgetLook.Full && platform.StandardWidgetLook != WidgetLook.Full)
                appearance = appearance with { WidgetLook = null };
            FollowSettingsInLayout(before);
            target.EnqueueDevice(Records());
        }
    }

    #endregion
}
