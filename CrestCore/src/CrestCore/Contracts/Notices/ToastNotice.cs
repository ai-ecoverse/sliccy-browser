namespace CrestCore.Contracts;

/// A notice the window shows for a moment in its notice capsule, asking
/// nothing of the person, as the Mac's `BrowserNotice` does: a copy that went
/// to the clipboard, a feature Crest does not offer here, an update found by
/// a scheduled check. Each member's `Text` is the Mac's String Catalog key
/// for the same words where the Mac shows them, `%@` standing for a version.
/// A notice travels as its index in `All`, so `All` is append-only.
public sealed class ToastNotice {
    #region Static Variables

    /// A page's address went to the clipboard, as `BrowserNotice.urlCopied` says.
    public static readonly ToastNotice CopiedUrl = new(name: "copiedUrl", text: "URL Copied",
        symbol: "checkmark.circle.fill", shellFeature: null);

    /// Text went to the clipboard, as `BrowserNotice.copied` says.
    public static readonly ToastNotice Copied = new(name: "copied", text: "Copied", symbol: "checkmark.circle.fill",
        shellFeature: null);

    /// A feature the engine would have shown that Crest has no words for yet,
    /// as `ChromiumUnavailableFeatureNotice.fallback` says.
    public static readonly ToastNotice Unavailable = new(name: "unavailable", text: "This is not available in Crest yet.",
        symbol: "info.circle", shellFeature: null);

    /// The engine's autofill, which Crest has not connected.
    public static readonly ToastNotice UnavailableAutofill = new(name: "unavailableAutofill",
        text: "Autofill is not connected in Crest yet.", symbol: "person", shellFeature: 0);

    /// The engine's payment autofill.
    public static readonly ToastNotice UnavailablePaymentAutofill = new(name: "unavailablePaymentAutofill",
        text: "Payment autofill is not available in Crest yet.", symbol: "creditcard", shellFeature: 1);

    /// The engine's address autofill.
    public static readonly ToastNotice UnavailableAddressAutofill = new(name: "unavailableAddressAutofill",
        text: "Address autofill is not available in Crest yet.", symbol: "person.text.rectangle", shellFeature: 2);

    /// The engine's autofill with AI.
    public static readonly ToastNotice UnavailableAutofillAI = new(name: "unavailableAutofillAI",
        text: "Autofill with AI is not available in Crest yet.", symbol: "sparkles", shellFeature: 3);

    /// The engine's profiles.
    public static readonly ToastNotice UnavailableProfiles = new(name: "unavailableProfiles",
        text: "Profiles are not available in Crest yet.", symbol: "person.crop.circle", shellFeature: 4);

    /// The engine's eye dropper.
    public static readonly ToastNotice UnavailableEyeDropper = new(name: "unavailableEyeDropper",
        text: "The eye dropper is not available in Crest yet.", symbol: "eyedropper", shellFeature: 5);

    /// The engine's caret browsing.
    public static readonly ToastNotice UnavailableCaretBrowsing = new(name: "unavailableCaretBrowsing",
        text: "Caret browsing is not available in Crest yet.", symbol: "text.cursor", shellFeature: 6);

    /// The engine's own private browsing options.
    public static readonly ToastNotice UnavailablePrivateBrowsing = new(name: "unavailablePrivateBrowsing",
        text: "This private browsing option is not available in Crest yet.", symbol: "eye.slash", shellFeature: 7);

    /// The engine's experiments page.
    public static readonly ToastNotice UnavailableExperiments = new(name: "unavailableExperiments",
        text: "Chrome Labs is not available in Crest.", symbol: "flask", shellFeature: 8);

    /// The engine's translation of a selection, which the Mac leaves to the system.
    public static readonly ToastNotice UnavailableTranslation = new(name: "unavailableTranslation",
        text: "Translating a selection is not available in Crest yet.", symbol: "translate", shellFeature: 9);

    /// A scheduled check found a newer build, named by its version.
    public static readonly ToastNotice UpdateAvailable = new(name: "updateAvailable",
        text: "Crest %@ is available in Settings › About", symbol: "arrow.down.circle.fill", shellFeature: null);

    /// An extension handles passwords in the page's Space, so Crest leaves
    /// them to it. Said once on a device.
    public static readonly ToastNotice PasswordsLeftToExtension = new(name: "passwordsLeftToExtension",
        text: "Your password manager extension handles passwords here", symbol: "puzzlepiece.extension.fill", shellFeature: null);

    /// A file of the library was damaged, so its last good copy stands in for
    /// it. Said in the first window that opens.
    public static readonly ToastNotice LibraryRestored = new(name: "libraryRestored",
        text: "Some of your library was damaged, so Crest restored an earlier copy of it", symbol: "externaldrive.badge.exclamationmark",
        shellFeature: null);

    public static IReadOnlyList<ToastNotice> All { get; } = [
        CopiedUrl, Copied, Unavailable, UnavailableAutofill, UnavailablePaymentAutofill, UnavailableAddressAutofill,
        UnavailableAutofillAI, UnavailableProfiles, UnavailableEyeDropper, UnavailableCaretBrowsing,
        UnavailablePrivateBrowsing, UnavailableExperiments, UnavailableTranslation, UpdateAvailable,
        PasswordsLeftToExtension, LibraryRestored,
    ];

    #endregion

    #region Variables

    /// The name the device store records a notice said once by.
    public string Name { get; }

    /// What the notice says, read by the person and by assistive technologies.
    [Localized(AllowsFormat = true)]
    public string Text { get; }

    /// The SF Symbol beside the words.
    public string Symbol { get; }

    /// The number Windows' shell reports a feature Crest does not offer by
    /// (`UnavailableFeature` in `crest_desktop_host.h`, in its order), for a
    /// notice that stands for one; null for every other notice.
    internal int? ShellFeature { get; }

    #endregion

    #region Constructors

    private ToastNotice(string name, string text, string symbol, int? shellFeature) {
        Name = name;
        Text = text;
        Symbol = symbol;
        ShellFeature = shellFeature;
    }

    #endregion

    #region Actions - Lookup

    public static ToastNotice? Named(string? name) => All.FirstOrDefault(notice => notice.Name == name);

    /// The notice for the feature Windows' shell numbers `feature`, or the
    /// general one for a number a newer shell sends before Crest has words for it.
    internal static ToastNotice ForShellFeature(int feature) =>
        All.FirstOrDefault(notice => notice.ShellFeature == feature) ?? Unavailable;

    #endregion
}
