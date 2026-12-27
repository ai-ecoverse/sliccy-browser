using CrestCore.Application;

namespace CrestCore.Contracts;

/// iCloud said the signed-in account may have changed: sync starts again
/// against whichever account is signed in now.
public sealed record ObserveCloudAccountAvailability : CloudSyncControlIntent {
    #region Actions - Sync

    /// Starts over against whichever account is signed in now.
    internal override List<CloudSyncStep> Steps(CloudSyncControl control) {
        var steps = control.ForgetRetries();
        if (control.Drop(restarts: control.IsRunning)) steps.Add(control.Step(CloudSyncStepKind.StopTransport));
        steps.AddRange(control.Start());
        return steps;
    }

    #endregion
}
