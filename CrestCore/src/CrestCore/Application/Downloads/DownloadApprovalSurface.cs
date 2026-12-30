using CrestCore.Contracts;

namespace CrestCore.Application;

/// How a question about a dangerous download shows in its window: a warning headed
/// by the file's name, the core's reasons, the engine's warning, where the
/// file came from and its Space. Going on with a download the core judged
/// dangerous, before it has a place, leads with Download, the default, and
/// says what the system does with the finished file. Keeping a file its engine
/// warned about leads with Cancel, the default, so Return keeps nothing.
/// Cancel answers Escape in both. Where the question can come up while the
/// person types in another Space, neither button is the default, so nothing
/// typed answers it, and Cancel is the first one Tab reaches.
internal sealed class DownloadApprovalSurface {
    #region Static Variables

    /// Whether to go on with a download the core judged dangerous.
    public static readonly DownloadApprovalSurface Proceeding = new(title: PromptLabel.DownloadQuestion, approve: PromptLabel.Download,
        approvesByDefault: true, notesMarking: true);

    /// Whether to keep a file its engine warned about.
    public static readonly DownloadApprovalSurface Keeping = new(title: PromptLabel.KeepQuestion, approve: PromptLabel.KeepDownload,
        approvesByDefault: false, notesMarking: false);

    #endregion

    #region Variables

    /// The heading, which names the file.
    private readonly PromptLabel title;

    /// The button that goes on with the download.
    private readonly PromptLabel approve;

    /// Whether the button that goes on is the default and comes first, rather
    /// than Cancel.
    private readonly bool approvesByDefault;

    /// Whether the question says what the system does with the finished file.
    private readonly bool notesMarking;

    #endregion

    #region Constructors

    private DownloadApprovalSurface(PromptLabel title, PromptLabel approve, bool approvesByDefault, bool notesMarking) {
        this.title = title;
        this.approve = approve;
        this.approvesByDefault = approvesByDefault;
        this.notesMarking = notesMarking;
    }

    #endregion

    #region Actions - Describing

    /// How the question `asked` asks shows in its window, for the Space and
    /// platform `context` names.
    public PromptSurface Surface(DownloadApprovalAsked asked, PromptContext context) =>
        new ButtonPrompt(Display(asked.Filename, asked.Reasons, asked.Warning, asked.SourceHost, context,
            context.Answering(new AnswerDownloadApproval(asked.PromptId, Approved: true)),
            context.Answering(new AnswerDownloadApproval(asked.PromptId, Approved: false))));

    /// The question about the file `filename` for the Space and platform
    /// `context` names, whose buttons make the moves `approving` and
    /// `declining`.
    public PromptDisplay Display(string filename, IReadOnlyList<DownloadRiskReason> reasons, DownloadWarning? warning, string? sourceHost,
        PromptContext context, PromptMove approving, PromptMove declining) {
        List<PromptText> paragraphs = [.. reasons.Select(reason => new PromptRiskReasonText(reason))];
        if (warning is not null) paragraphs.Add(new PromptWarningText(warning));
        if (Origin(sourceHost, context) is { } origin) paragraphs.Add(origin);
        if (notesMarking && context.Platform.Downloads.Marking is { } marking) paragraphs.Add(marking.Plain());
        var hasDefault = !context.Platform.Downloads.AsksAcrossSpaces;
        var goesOn = new PromptAction(approve.Plain(), AccessibilityTitle: null, IsDestructive: false, IsDefault: hasDefault && approvesByDefault,
            AnswersEscape: false, approving);
        var cancels = new PromptAction(PromptLabel.Cancel.Plain(), AccessibilityTitle: null, IsDestructive: false,
            IsDefault: hasDefault && !approvesByDefault, AnswersEscape: true, declining);
        return new(title.Naming(PromptLiteral.Filename.Text(filename)), paragraphs,
            approvesByDefault || !hasDefault ? [goesOn, cancels] : [cancels, goesOn], Warns: true);
    }

    /// Where the file came from and its Space, as far as either is known.
    private static PromptText? Origin(string? sourceHost, PromptContext context) {
        var source = sourceHost is null ? null : PromptLiteral.Host.Text(sourceHost);
        if (context.SpaceName.Length == 0) return source is null ? null : PromptLabel.DownloadSource.Naming(source);
        return source is null ? PromptLabel.DownloadSpace.Naming(context.Space)
            : PromptLabel.DownloadSourceAndSpace.Pairing(source, context.Space);
    }

    #endregion
}
