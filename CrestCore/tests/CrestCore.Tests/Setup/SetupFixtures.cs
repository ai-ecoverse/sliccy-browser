using System.Text;
using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.SessionFixtures;

namespace CrestCore.Tests;

/// Spaces another browser hands to setup, and the state setup answers with.
internal static class SetupFixtures {
    #region Actions - Imported Spaces

    /// Spaces as `ImportSpaces` carries them, read from the stored format.
    internal static IReadOnlyList<SpaceState> ReadSpaces(params JsonNode[] spaces) =>
        NativeWorkspaceImport.Decoded(ImportedSpaces(spaces));

    /// Spaces in the stored format, as a review or manual setup carries them.
    internal static byte[] ImportedSpaces(params JsonNode[] spaces) =>
        Encoding.UTF8.GetBytes(new JsonArray([.. spaces.Select(space => space.DeepClone())]).ToJsonString());

    /// A stored-format Space with its own identities, named `name`, holding `tabs`.
    internal static JsonObject ImportedSpace(string name, params JsonObject[] tabs) => new() {
        ["id"] = SwiftId(Guid.NewGuid()),
        ["profile"] = new JsonObject { ["id"] = Guid.NewGuid().ToString().ToUpperInvariant() },
        ["name"] = name,
        ["symbol"] = "globe",
        ["accent"] = "indigo",
        ["tabs"] = new JsonArray([.. tabs]),
        ["folders"] = new JsonArray(),
        ["history"] = new JsonArray(),
        ["archivedTabs"] = new JsonArray()
    };

    /// A stored-format open tab at `url` in `placement`, in `folder` when named.
    internal static JsonObject ImportedTab(string url, string placement = "current", Guid? folder = null) {
        var tab = new JsonObject {
            ["id"] = SwiftId(Guid.NewGuid()),
            ["title"] = url,
            ["url"] = url,
            ["placement"] = placement,
            ["lastActivatedAt"] = 800000000.0
        };
        if (placement != "current") tab["savedURL"] = url;
        if (folder is { } id) tab["folderID"] = SwiftId(id);
        return tab;
    }

    internal static SpaceCustomization Customization(string name, string symbol = "star") =>
        new(name, symbol, SpaceAccent.Teal, SpaceBranding.Normalized(StoredSessionCodec.DecodeBranding(new JsonObject())));

    #endregion

    #region Actions - Reading

    /// Opens setup over `device`'s workspace and reviews `spaces`, as Arc
    /// brought them.
    internal static SetupImportReview Reviewing(TestDevice device, params JsonNode[] spaces) {
        device.Send(new StartSetup(device.Workspace, SetupEntry.ImportBrowser));
        device.Send(new OfferImportSources([ImportSource.Arc]));
        device.Send(new ToggleImportSource(ImportSource.Arc));
        device.Send(new ContinueImport());
        return Flowing(device.Send(new ReviewImport(ImportSource.Arc, ReadSpaces(spaces), []))).Review!;
    }

    /// The flow the last `SetupFlowChanged` among `changes` published.
    internal static SetupFlowState Flowing(IReadOnlyList<Change> changes) =>
        Assert.IsType<SetupFlowChanged>(changes.Last(change => change is SetupFlowChanged)).Flow!;

    #endregion
}
