namespace CrestCore.Contracts;

public sealed partial class BrowserCommand {
    #region Static Variables

    /// Opens Settings, as a button a person stands in a touch layout. Every
    /// other platform keeps Settings in its application menu.
    public static readonly BrowserCommand OpenSettings = new(Kinds.OpenSettings, name: "openSettings", CommandSection.Crest,
        title: "Settings", symbol: "gearshape", offersInPalette: false, offersInShortcuts: false,
        supportedOn: platform => platform.ArrangesByTouch,
        agents: AgentAccess.NotOffered,
        perform: turn => turn.Request(new OpenSettings()));

    #endregion
}
