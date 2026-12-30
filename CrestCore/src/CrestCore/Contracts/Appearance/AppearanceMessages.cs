namespace CrestCore.Contracts;

#region Records

/// How tabs and pins look on every Space on this device. `Color` is
/// the accent selected tabs and pins wear, or null where they follow each
/// Space's.
[Observed]
public sealed record TabAppearance(TabBorderScope Borders, bool OutlinesSelectedTabs, SelectedTabStyle SelectedTabStyle,
    double SelectedTabOpacity, bool TintsSelectedPins, bool UsesWebsitePinColor, bool DimsUnloadedTabs, double PinFill,
    double PinGlow, double HoverFill, BrandColor? Color, TabStatusStyle StatusStyle, bool ShowsAudioVisualizer);

/// How the address field and the command palette look on every Space on this
/// device. `Color` is the accent the field wears, or null where it follows
/// each Space's. `OpensNewTabAtField` has New Tab open the palette at a field
/// along the window's top or bottom, and `OpensAddressCentered` has editing
/// the address open it over the window's middle instead of at that field.
/// `AlignsLeft` places a top bar's address at the left until editing begins.
[Observed]
public sealed record AddressAppearance(double Fill, double Border, bool UsesAccentWhenEditing, bool AnimatesIntoCommandPalette,
    bool TintsPaletteWithSpaceAccent, bool ShowsCopyUrlButton, bool OpensNewTabAtField, bool OpensAddressCentered,
    AddressDisplay Display, BrandColor? Color, bool AlignsLeft);

/// How folders read in every Space on this device. A Space's own folder color
/// travels with its branding.
[Observed]
public sealed record FolderAppearance(bool AlwaysVisible, bool ShowsTabCounts, bool ShowsBorders, bool IconOnly, bool TintsTitle);

/// How groups read in every Space on this device. By default a group shows
/// its name alone and lights up with its tabs on hover.
[Observed]
public sealed record GroupAppearance(bool AlwaysVisible, bool ShowsTabCounts, bool ShowsBorders, bool TintsTitle);

#endregion

#region Changes

/// This device's appearance changed, or a platform starting asked for it.
public sealed record DeviceAppearanceChanged(DeviceAppearance Appearance) : Change;

#endregion
