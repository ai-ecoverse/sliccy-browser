namespace CrestCore.Contracts;

/// The notice the window shows, as `UnavailableFeatureNotice` chooses it.
/// `Notice`: the notice, with its words and symbol.
public sealed record ChosenNotice(ToastNotice Notice);

/// The app says `Notice` in the window the person is looking at. The core
/// publishes one it says once on a device only that once.
public sealed record NoticeDue(ToastNotice Notice) : Change;
