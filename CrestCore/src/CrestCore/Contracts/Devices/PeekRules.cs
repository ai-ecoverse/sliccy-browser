namespace CrestCore.Contracts;

/// How the platform opens, sizes and previews Peek.
internal sealed class PeekRules {
    #region Variables

    /// Whether dragging a link out of a page can open it in Peek, which a
    /// person turns on or off on devices that support the gesture.
    internal bool SupportsDraggingLinks { get; }

    /// Whether a person chooses if the page behind Peek is dimmed, where Peek
    /// floats over a page it lets show around it.
    internal bool SupportsBackgroundDimming { get; }

    /// Whether a person chooses how much of the room beside the sidebar Peek
    /// takes, where it floats in that room rather than filling the screen.
    internal bool SupportsSizing { get; }

    /// Whether Settings can float a sample Peek over itself, where Settings is
    /// a tab a Peek can open over, so a person can try the Peek they chose.
    internal bool SupportsSample { get; }

    #endregion

    #region Constructors

    /// Sets the rules for one platform.
    internal PeekRules(
        bool supportsDraggingLinks,
        bool supportsBackgroundDimming,
        bool supportsSizing,
        bool supportsSample) {
        SupportsDraggingLinks = supportsDraggingLinks;
        SupportsBackgroundDimming = supportsBackgroundDimming;
        SupportsSizing = supportsSizing;
        SupportsSample = supportsSample;
    }

    #endregion
}
