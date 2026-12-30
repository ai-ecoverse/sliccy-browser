namespace CrestCore.Contracts;

/// Whether this process may not show a Space, and whether this device is
/// deleting it, as its workspace publishes them.
internal readonly record struct SpaceAvailability(bool IsLocked, bool IsDeleting);
