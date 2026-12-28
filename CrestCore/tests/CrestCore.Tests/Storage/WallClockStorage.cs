using Xunit;

namespace CrestCore.Tests;

/// The tests that measure how soon a save reaches the disk against the real
/// clock. They run one at a time, after every other test, so a busy runner
/// can't make a save miss its window.
[CollectionDefinition(nameof(WallClockStorage), DisableParallelization = true)]
public sealed class WallClockStorage;
