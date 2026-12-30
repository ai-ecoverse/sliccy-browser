using CrestCore.Contracts;

namespace CrestCore.Application;

/// A row that opens another Settings page: the destination `destination`
/// names, offered wherever this device and its engines offer that destination
/// (and `offered` says, where one is given), with that destination's symbol
/// beside its title where the row shows it.
internal sealed class DestinationRowDescription : SettingsRowDescription {
    #region Variables

    private readonly Func<SettingsDestination> destination;
    private readonly bool showsSymbol;

    #endregion

    #region Constructors

    internal DestinationRowDescription(SettingsItem item, Func<SettingsDestination> destination,
        Func<SettingsPageContext, bool>? offered = null, Func<SettingsPageContext, bool>? enabled = null,
        bool showsSymbol = false)
        : base(item,
            context => destination().IsOffered(context.Platform, context.Offers, context.HasNativeLoginDevelopment)
                && (offered?.Invoke(context) ?? true),
            enabled) {
        this.destination = destination;
        this.showsSymbol = showsSymbol;
    }

    #endregion

    #region Actions - Answering

    protected override SettingsControl Control(SettingsPageContext context) {
        var opened = destination();
        return new SettingsDestinationControl(opened, showsSymbol ? opened.Symbol : null);
    }

    #endregion
}
