namespace CrestCore.Contracts;

#region Records

/// A bar as an edit leaves it, and whether the bar or its column has no room
/// for that.
public sealed record BarEdited(BarLayout Layout, bool IsFull);

/// A starting bar an editor offers: the bar it gives this device, what of it
/// the screen shows, and whether the person's bar already stands that way.
public sealed record BarPresetOffer(BarPreset Preset, BarLayout Layout, BarFitted Fitted, bool IsCurrent);

/// The starting bars an editor offers, in order.
public sealed record BarPresetOffers(IReadOnlyList<BarPresetOffer> Presets);

#endregion

#region Changes

/// This device's bar changed, or a platform starting asked for it, with what
/// its history now holds.
public sealed record BarLayoutChanged(BarLayout Layout, LayoutHistory History) : Change;

#endregion

#region Rejections

/// The bar, or its column, has no room for what the person put there.
public sealed record BarIsFull : Rejection;

#endregion
