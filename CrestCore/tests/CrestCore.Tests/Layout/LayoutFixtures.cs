using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// The device's window layout as its core announces it and its store keeps it.
internal static class LayoutFixtures {
    #region Static Variables

    /// How a Mac draws pieces at the standard sizes, with two Spaces.
    internal static readonly LayoutDrawingFacts Drawing =
        new(HeldWidth: 26, HeldHeight: 26, SpanningHeight: 74, WidgetsHeight: 64, TabRowPitch: 38, SpaceCount: 2);

    /// What an edit knows of a device whose person changed no sizes.
    internal static readonly LayoutEditFacts EditFacts = new(LayoutGrid.DesignedGap,
        new(Requested: 4, MinimumTileWidth: 48, TileSpacing: LayoutGrid.DesignedGap, TileInset: 0));

    #endregion

    #region Actions - Reading

    internal static DeviceLayout Layout(IReadOnlyList<Change> changes) => changes.OfType<DeviceLayoutChanged>().Last().Layout;

    /// The layout document the store holds.
    internal static string StoredLayout(StorageDirectory directory) {
        using var store = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadOnly);
        return store.KeptLayout()!;
    }

    #endregion

    #region Actions - Standing

    /// `layout` in the editor of a window 800 tall that shows its page only,
    /// while `stretch` is dragged, or a piece is carried that was picked up
    /// with the sidebar along `sidebar`.
    internal static StandLayout Drawn(DeviceLayout layout, double width, LayoutStretch? stretch = null, LayoutEdge? sidebar = null) =>
        new(layout,
            new WindowFacts(width, 800, LayoutEdge.StandardSideWidth, SidebarShown: false, SidebarDocked: false, PageOnly: true,
                LayoutGrid.DesignedGap, Drawing),
            new LayoutColumnFacts(LayoutGrid.DesignedGap, Drawing.TabRowPitch, PinnedHeight: 48, TileInset: 4, Drawing.WidgetsHeight,
                PinCount: 3, ExtensionPins: 2, StretchId: null, StretchLength: 0, Drawing.SpaceCount),
            new LayoutEditorFacts(BlockGap: 8, TitleLine: null, MostPins: 3, PinnedPitch: 56, PinnedGap: 8,
                new LayoutPinRows(Requested: 4, MinimumTileWidth: 48, TileSpacing: 8, TileInset: 4),
                HeldButton: 24, HeldInset: 9,
                new LayoutGripFacts(RingLine: 3, Thickness: 7, Length: 24, Least: 10, Reach: 4, Clearance: 2, PlateInset: 1, GrabberReach: 6,
                    HandleLength: 64, HandleDepth: 16, CornerHandle: 28, Badge: 18, BadgeReach: 11)),
            stretch, Carried: null, sidebar);

    #endregion

    #region Actions - Storing

    /// Puts `document` in the store in place of its layout.
    internal static void StoreLayout(StorageDirectory directory, string document) {
        using var store = SqliteConnection.Open(directory.InLibrary(LibraryFile.Device), Sqlite.OpenReadWrite);
        store.Execute($"INSERT OR REPLACE INTO device_layout(id, document) VALUES(0, '{document.Replace("'", "''", StringComparison.Ordinal)}')");
    }

    /// Waits until the layout document the store holds meets `saved`, having
    /// the app save what it has not yet.
    internal static void AwaitStored(CrestApp app, StorageDirectory directory, Func<string, bool> saved) {
        var deadline = DateTime.UtcNow.AddSeconds(10);
        app.Storage!.Expedite();
        while (!saved(StoredLayout(directory))) {
            Assert.True(DateTime.UtcNow < deadline, "The store never saved the layout.");
            Thread.Sleep(20);
        }
    }

    #endregion
}
