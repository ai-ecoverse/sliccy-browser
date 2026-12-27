using System.Text.Json.Nodes;

using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Tests;

/// The files a person imports, and what the core reads from them.
internal static class ImportFixtures {
    #region Static Variables

    internal static readonly DateTimeOffset ImportedAt = new(2026, 9, 26, 12, 0, 0, TimeSpan.Zero);

    #endregion

    #region Actions - Files

    /// The path of `file` in the import fixture `name`.
    internal static string ImportFixture(string name, string file) =>
        Path.Combine(AppContext.BaseDirectory, "Portability", "Fixtures", name, file);

    /// A Chrome bookmark file holding a link to each of `links`, named for
    /// it, in its bookmarks bar.
    internal static string Bar(params string[] links) => new JsonObject {
        ["roots"] = new JsonObject {
            ["bookmark_bar"] = new JsonObject {
                ["type"] = "folder",
                ["name"] = "Bar",
                ["children"] = new JsonArray([.. links.Select(link => (JsonNode)new JsonObject {
                    ["type"] = "url",
                    ["name"] = link,
                    ["url"] = $"https://{link}.example/"
                })])
            }
        }
    }.ToJsonString();

    #endregion

    #region Actions - Reading

    /// An app that reads imports at `ImportedAt`, naming unnamed Spaces with
    /// the texts the platform resolved.
    internal static CrestApp Importer(params ImportSpaceNames[] names) =>
        new(new AppConfiguration(null, DevicePlatform.Desktop, names.Length == 0 ? null : names), new TestClock(ImportedAt), new TestIds());

    /// A Space's tabs in order, each with its placement, address and the title
    /// of the folder holding it.
    internal static (string Title, TabPlacement Placement, string? Url, string? Folder)[] TabsOf(SpaceState space) =>
        [.. space.Tabs.Select(tab => (tab.Title, tab.Placement, tab.Url, space.Folders.FirstOrDefault(folder => folder.Id == tab.FolderId)?.Title))];

    /// A Space's folders in order, each with the title of its parent.
    internal static (string Title, string? Parent)[] FoldersOf(SpaceState space) =>
        [.. space.Folders.Select(folder => (folder.Title, space.Folders.FirstOrDefault(parent => parent.Id == folder.ParentId)?.Title))];

    #endregion
}
