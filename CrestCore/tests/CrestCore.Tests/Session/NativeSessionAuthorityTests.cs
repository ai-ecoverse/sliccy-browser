using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

public sealed class NativeSessionAuthorityTests {
    [Fact]
    public void NativeAuthorityKeepsEarlierCheckpointStable() {
        var session = SavedSession().Document["session"]!;
        using var device = new TestDevice(session);
        var authority = device.Authority;
        var before = authority.Checkpoint();
        var original = before.Read("core");
        device.Send(Renaming(device.Workspace, session, "Updated native title"));
        Assert.Equal(original, before.Read("core"));
        var after = JsonNode.Parse(authority.Checkpoint().Read("core"))!;
        Assert.Equal("Updated native title", after["spaces"]![0]!["tabs"]![0]!["customTitle"]!.GetValue<string>());
        Assert.True(JsonNode.DeepEquals(session["spaces"]![0]!["branding"], after["spaces"]![0]!["branding"]));
        Assert.Empty(after["spaces"]![0]!["history"]!.AsArray());
    }
}
