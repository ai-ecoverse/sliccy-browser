using CrestCore.Application;

namespace CrestCore.Contracts;

/// The viewport choices for the page that opened BrowserDeveloperViewportMenu.
public sealed record DeveloperViewportMenu(Guid PageId, DeveloperViewportPreset Selected)
    : Query<MenuAnswer> {
    #region Actions - Answering

    internal override MenuAnswer Answer(CrestApp app) {
        if (!app.Device.Platform.SupportsDeveloperToolbar) return new([]);
        return new MenuBuilder().Add(DeveloperViewportPreset.All.Select(Row)).Build();
    }

    private MenuRow Row(DeveloperViewportPreset preset) {
        var name = new MenuDeveloperViewportTitle(preset);
        var title = preset.Size is { } size ? MenuLabel.ViewportWithSize.WithPair(name, $"{size.Width} × {size.Height}") : name;
        return new MenuToggleRow(title, new SymbolMenuIcon(preset.Symbol),
            new DeveloperViewportChoice(PageId, preset), IsChecked: preset == Selected);
    }

    #endregion
}
