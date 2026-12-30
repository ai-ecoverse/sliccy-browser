namespace CrestCore.Contracts;

/// How a platform presents, saves and answers for downloads.
internal sealed class DownloadRules {
    #region Variables

    /// The byte-size unit convention this platform uses for file sizes (decimal
    /// on Apple platforms, binary on Windows).
    internal ByteSizeStyle ByteSizeStyle { get; }

    /// What the question whether to go on with a dangerous download says the
    /// system does with the finished file: macOS quarantines it, Windows marks
    /// it as from the internet, and iPhone and iPad say nothing.
    internal PromptLabel? Marking { get; }

    /// Whether a non-null download destination must end in a filename. True on
    /// Windows, where the shell answers with a path from its Save chooser or a
    /// free path in Downloads.
    internal bool RequiresDestinationFilename { get; }

    /// Whether the window that owns a download's question asks and answers it
    /// whichever Space it shows, while the download's Space remains
    /// accessible. Its question then has no default button, since the person
    /// may be typing elsewhere. True on Windows, where a window's queue asks;
    /// the Apple apps ask as soon as the core does.
    internal bool AsksAcrossSpaces { get; }

    /// Whether cancelling a download with a waiting question requires its
    /// owning window. True on Windows, where download rows send choices in
    /// their window's command context; the Apple apps also cancel with a bare
    /// intent.
    internal bool RequiresOwningWindowToCancelWhenPrompted { get; }

    /// Whether a Space's Browsing settings offer to ask where each download is
    /// saved, which the Mac's download panel and Windows' Save dialog then ask.
    internal bool AsksWhereToSave { get; }

    /// Whether a finished download is announced only in the windows that show
    /// a Space of its profile. True on Windows, where a notice belongs to its
    /// window; the Apple apps announce it once for the whole app.
    internal bool AnnouncesInWindowsOnItsSpace { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal DownloadRules(
        ByteSizeStyle byteSizeStyle,
        PromptLabel? marking,
        bool requiresDestinationFilename,
        bool asksAcrossSpaces,
        bool requiresOwningWindowToCancelWhenPrompted,
        bool asksWhereToSave,
        bool announcesInWindowsOnItsSpace) {
        ByteSizeStyle = byteSizeStyle;
        Marking = marking;
        RequiresDestinationFilename = requiresDestinationFilename;
        AsksAcrossSpaces = asksAcrossSpaces;
        RequiresOwningWindowToCancelWhenPrompted = requiresOwningWindowToCancelWhenPrompted;
        AsksWhereToSave = asksWhereToSave;
        AnnouncesInWindowsOnItsSpace = announcesInWindowsOnItsSpace;
    }

    #endregion
}
