namespace CrestCore.Contracts;

/// A starting layout for touch an editor offers: the layout it gives this
/// device, and whether the shown layout already is that one.
public sealed record TouchLayoutPresetOffer(TouchLayoutPreset Preset, DeviceLayout Layout, bool IsCurrent);

/// The starting layouts for touch an editor offers, in order.
public sealed record TouchLayoutPresetOffers(IReadOnlyList<TouchLayoutPresetOffer> Presets);

/// The pieces the tray offers, in order.
public sealed record TouchPieceOffers(IReadOnlyList<TouchLayoutPiece> Pieces);
