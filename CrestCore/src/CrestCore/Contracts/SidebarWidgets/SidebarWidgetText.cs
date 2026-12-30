namespace CrestCore.Contracts;

/// Text a sidebar widget's card shows, which each platform resolves in the
/// person's language.
[ContractUnion(ResolvesToText = true)]
public abstract record SidebarWidgetText;

/// Text shown as it is: a page's, a tab's or a release's own title.
public sealed record SidebarWidgetLiteralText(string Text) : SidebarWidgetText;

/// A label with no arguments.
public sealed record SidebarWidgetLabelText(SidebarWidgetLabel Label) : SidebarWidgetText;

/// A label that spells `%@` for `Argument`.
public sealed record SidebarWidgetNamedText(SidebarWidgetLabel Label, SidebarWidgetText Argument) : SidebarWidgetText;

/// A label that spells `%@` twice, for `First` and then `Second`.
public sealed record SidebarWidgetPairText(SidebarWidgetLabel Label, SidebarWidgetText First, SidebarWidgetText Second)
    : SidebarWidgetText;

/// Where an update stands, `UpdateStep.Title`.
[LocalizedSource(nameof(UpdateStep.Title))]
public sealed record SidebarWidgetStepTitleText(UpdateStep Step) : SidebarWidgetText;

/// Where an update stands in a word or two, `UpdateStep.WidgetStatus`.
[LocalizedSource(nameof(UpdateStep.WidgetStatus))]
public sealed record SidebarWidgetStepStatusText(UpdateStep Step) : SidebarWidgetText;
