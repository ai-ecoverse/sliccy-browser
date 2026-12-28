using CrestCore.Contracts;

namespace CrestCore.Application;

/// A row that chooses one of several options from a menu: the options this
/// device offers, in order, which of them is chosen now, each option's title
/// and icon, and the intent that chooses it, which picking it commits at once,
/// or, where the row says so, once the person confirms. An option's title may
/// read the page's context, as a key's name reads the platform's keyboard, the
/// line under the row may follow the option chosen now, and an option may name
/// the search provider it chooses.
/// `TOption` is what the row chooses among, such as a fixed set's members or
/// the session's Spaces.
internal sealed class MenuChoiceRowDescription<TOption> : SettingsRowDescription {
    #region Variables

    private readonly Func<SettingsPageContext, IReadOnlyList<TOption>> options;
    private readonly Func<SettingsPageContext, TOption, bool> isSelected;
    private readonly Func<SettingsPageContext, TOption, SettingsText> title;
    private readonly Func<TOption, MenuIcon?> icon;
    private readonly Func<SettingsPageContext, TOption, Intent> choosing;
    private readonly Func<SettingsPageContext, TOption, Intent, SettingsCommit> committing;
    private readonly Func<SettingsPageContext, TOption, SearchProvider?> provider;

    #endregion

    #region Constructors

    internal MenuChoiceRowDescription(SettingsItem item, Func<SettingsPageContext, IReadOnlyList<TOption>> options,
        Func<SettingsPageContext, TOption, bool> isSelected, Func<SettingsPageContext, TOption, SettingsText> title,
        Func<SettingsPageContext, TOption, Intent> choosing, Func<TOption, MenuIcon?>? icon = null,
        Func<SettingsPageContext, bool>? offered = null, Func<SettingsPageContext, bool>? enabled = null,
        Func<SettingsPageContext, SettingsText?>? subtitle = null,
        Func<SettingsPageContext, TOption, Intent, SettingsCommit>? committing = null,
        Func<SettingsPageContext, TOption, SearchProvider?>? provider = null)
        : base(item, offered, enabled, subtitle) {
        this.options = options;
        this.isSelected = isSelected;
        this.title = title;
        this.choosing = choosing;
        this.icon = icon ?? (_ => null);
        this.committing = committing ?? ((_, _, intent) => new SettingsImmediateCommit(intent));
        this.provider = provider ?? ((_, _) => null);
    }

    /// A row whose options are titled the same on every device. Choosing an
    /// option commits what `committing` makes of the intent that chooses it,
    /// at once where it is null.
    internal MenuChoiceRowDescription(SettingsItem item, Func<SettingsPageContext, IReadOnlyList<TOption>> options,
        Func<SettingsPageContext, TOption, bool> isSelected, Func<TOption, SettingsText> title,
        Func<SettingsPageContext, TOption, Intent> choosing, Func<TOption, MenuIcon?>? icon = null,
        Func<SettingsPageContext, bool>? offered = null, Func<SettingsPageContext, bool>? enabled = null,
        Func<SettingsPageContext, SettingsText?>? subtitle = null,
        Func<SettingsPageContext, TOption, Intent, SettingsCommit>? committing = null,
        Func<SettingsPageContext, TOption, SearchProvider?>? provider = null)
        : this(item, options, isSelected, (_, option) => title(option), choosing, icon, offered, enabled, subtitle, committing,
            provider) {
    }

    #endregion

    #region Actions - Answering

    protected override SettingsControl Control(SettingsPageContext context) => new SettingsMenuControl([
        .. options(context).Select(option => new SettingsOption(title(context, option), icon(option), isSelected(context, option),
            committing(context, option, choosing(context, option)), provider(context, option)))
    ]);

    #endregion
}
