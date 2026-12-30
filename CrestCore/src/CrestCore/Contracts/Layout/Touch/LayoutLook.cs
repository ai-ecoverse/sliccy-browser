namespace CrestCore.Contracts;

/// How the open tabs, the pinned tabs and what plays look. They are settings of
/// the device, which the touch editor changes beside the layout, so its Undo
/// takes back both.
public sealed record LayoutLook(OpenTabsLook OpenTabs, PinLayout Pins, WidgetLook Widgets) {
    #region Actions - Reading

    /// The look `appearance` gives a device of `platform`.
    internal static LayoutLook Of(DeviceAppearance appearance, DevicePlatform platform) =>
        new(appearance.OpenTabsLook, appearance.PinLayout, appearance.WidgetLook ?? platform.StandardWidgetLook);

    #endregion

    #region Actions - Wearing

    /// `appearance` in this look, on a device of `platform`. A person who never
    /// picked how widgets look still hasn't where the look is the platform's
    /// own.
    internal DeviceAppearance On(DeviceAppearance appearance, DevicePlatform platform) => appearance with {
        OpenTabsLook = OpenTabs,
        PinLayout = Pins,
        WidgetLook = appearance.WidgetLook is null && Widgets == platform.StandardWidgetLook ? null : Widgets
    };

    #endregion
}
