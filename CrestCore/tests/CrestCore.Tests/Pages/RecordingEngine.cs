using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// An engine binding under test. It records every command it runs, fails
/// when one runs on the stack of another, and runs `OnCommand` on each.
internal sealed class RecordingEngine {
    private bool running;

    public List<EngineCommand> Commands { get; } = [];

    public Action<EngineCommand>? OnCommand { get; set; }

    public void Run(EngineCommand command) {
        Assert.False(running, $"{command} ran on the stack of another command.");
        running = true;
        try {
            Commands.Add(command);
            OnCommand?.Invoke(command);
        } finally {
            running = false;
        }
    }
}
