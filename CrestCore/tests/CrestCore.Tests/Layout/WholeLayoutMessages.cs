using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Tests;

/// Keeps `Layout` whole as the device's layout, as no client does, so a test
/// can hold the device to a layout of its own making.
internal sealed record ReviseDeviceLayout(DeviceLayout Layout, long ExpectedRevision) : DeviceLayoutIntent {
    internal override void Apply(Device device, CoreTurn turn) => device.ReviseLayout(turn.Changes, Layout, ExpectedRevision);
}

/// The first rule `Layout` breaks as the device would keep it, or none.
internal sealed record CheckDeviceLayout(DeviceLayout Layout) : Query<LayoutCheck> {
    internal override LayoutCheck Answer(CrestApp app) => new(app.Device.CheckLayout(Layout));
}

internal sealed record LayoutCheck(LayoutProblem? Problem);
