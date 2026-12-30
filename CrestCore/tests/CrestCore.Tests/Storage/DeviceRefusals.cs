using System.Collections.Concurrent;
using System.Runtime.ExceptionServices;

using CrestCore.Application;

namespace CrestCore.Tests;

/// What the device refused the test that made this, and the tasks it started
/// since, until it is disposed. The core turns a refused write into a state or
/// a rejection that no longer names the error, so a test that fails on one
/// says here what it was.
internal sealed class DeviceRefusals : IDisposable {
    #region Variables

    /// The refusals the code running now reports to, which a task inherits.
    private static readonly AsyncLocal<DeviceRefusals?> Listening = new();

    private readonly ConcurrentQueue<string> heard = new();

    #endregion

    #region Constructors

    public DeviceRefusals() {
        Listening.Value = this;
        AppDomain.CurrentDomain.FirstChanceException += Hear;
    }

    #endregion

    #region Actions - Listening

    /// Runs on the thread that threw, before anything catches the error.
    private void Hear(object? sender, FirstChanceExceptionEventArgs thrown) {
        if (Listening.Value == this && thrown.Exception is (StorageException or IOException or UnauthorizedAccessException))
            heard.Enqueue($"{thrown.Exception.GetType().Name} 0x{thrown.Exception.HResult:X8}: {thrown.Exception.Message}");
    }

    public void Dispose() {
        AppDomain.CurrentDomain.FirstChanceException -= Hear;
        Listening.Value = null;
    }

    #endregion

    #region Actions - Describing

    public override string ToString() => heard.IsEmpty ? "The device refused nothing." : "The device refused: " + string.Join("; ", heard.Distinct());

    #endregion
}
