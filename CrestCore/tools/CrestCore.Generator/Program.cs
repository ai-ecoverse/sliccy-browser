using CrestCore.Contracts;

namespace CrestCore.Generator;

/// Generates the contract codecs and models from the C# contract records.
///
/// `mise run generate [--check]`, or `dotnet run --project CrestCore/tools/CrestCore.Generator -- [--check] [--root PATH] [--catalog PATH]`
/// writes the C# codec, the two Swift files, the C tag header, the C++
/// engine codec and the desktop interface's TypeScript models and codec.
/// With `--check` it writes nothing and fails when any output is stale.
/// Either way it fails when a Swift source other than its own calls a
/// wire initializer, or when a view source reads a read-model object's whole
/// record.
internal static class Program {
    #region Static Variables

    private const string CheckOption = "--check";
    private const string RootOption = "--root";
    private const string CatalogOption = "--catalog";

    #endregion

    #region Actions - Generation

    public static int Main(string[] args) {
        try {
            var (check, root, catalogPath) = ParseArguments(args);
            var catalog = StringCatalog.Load(catalogPath);
            var schema = ContractSchema.Load(typeof(Intent).Assembly);
            var outputs = new Dictionary<string, string> {
                ["CrestCore/src/CrestCore.Native/Generated/ContractCodec.g.cs"] = CSharpCodecEmitter.Emit(schema),
                ["CrestShared/Infrastructure/Core/Generated/CoreContracts.generated.swift"] = SwiftEmitter.EmitContracts(schema),
                ["CrestShared/Infrastructure/Core/Generated/CoreCodec.generated.swift"] = SwiftEmitter.EmitCodec(schema),
                ["CrestContracts/include/crest_contracts.h"] = CHeaderEmitter.Emit(schema),
                ["CrestContracts/include/crest_engine_contract.h"] = CppCodecEmitter.Emit(schema.Engine),
                ["CrestDesktop/ui/packages/contracts/src/contracts.generated.ts"] = TypeScriptEmitter.Emit(schema, catalog)
            };
            int result = check ? Check(root, outputs) : Write(root, outputs);
            var sources = SwiftSources(root, outputs.Keys).ToList();
            var misuses = SwiftEmitter.WireInitializerCalls(schema, sources).Concat(SwiftEmitter.WholeRecordReads(schema, sources)).ToList();
            foreach (var misuse in misuses) Console.Error.WriteLine($"error: {misuse}");
            return misuses.Count == 0 ? result : 1;
        } catch (ContractSchemaException error) {
            Console.Error.WriteLine($"error: {error.Message}");
            return 2;
        }
    }

    private static int Write(string root, Dictionary<string, string> outputs) {
        foreach (var (path, text) in outputs) {
            string file = Path.Combine(root, path);
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            if (File.Exists(file) && File.ReadAllText(file) == text) continue;
            File.WriteAllText(file, text);
            Console.WriteLine($"Generated {path}");
        }
        Console.WriteLine("Contract sources are current.");
        return 0;
    }

    private static int Check(string root, Dictionary<string, string> outputs) {
        var stale = outputs.Where(output => {
            string file = Path.Combine(root, output.Key);
            return !File.Exists(file) || File.ReadAllText(file) != output.Value;
        }).Select(output => output.Key).ToList();
        foreach (var path in stale) Console.Error.WriteLine($"error: {path} is stale. Run `mise run generate`.");
        if (stale.Count == 0) Console.WriteLine("Contract sources are current.");
        return stale.Count == 0 ? 0 : 1;
    }

    /// Every Swift source under the root except the generator's own outputs,
    /// by its path from the root. Hidden directories, such as `.git` and
    /// `.build`, and linked ones are skipped.
    private static IEnumerable<(string Path, string Text)> SwiftSources(string root, IEnumerable<string> outputs) {
        var generated = outputs.ToHashSet(StringComparer.Ordinal);
        var options = new EnumerationOptions {
            RecurseSubdirectories = true,
            AttributesToSkip = FileAttributes.Hidden | FileAttributes.System | FileAttributes.ReparsePoint
        };
        return Directory.EnumerateFiles(root, "*.swift", options)
            .Select(file => Path.GetRelativePath(root, file).Replace(Path.DirectorySeparatorChar, '/'))
            .Where(path => !generated.Contains(path))
            .Order(StringComparer.Ordinal)
            .Select(path => (path, File.ReadAllText(Path.Combine(root, path))));
    }

    #endregion

    #region Actions - Arguments

    /// Reads every argument before anything is generated, so a mistyped one
    /// writes nothing. The catalog is the root's `Localizable.xcstrings` by
    /// default.
    private static (bool Check, string Root, string CatalogPath) ParseArguments(string[] args) {
        bool check = false;
        string? root = null;
        string? catalogPath = null;
        for (int index = 0; index < args.Length; index++) {
            switch (args[index]) {
                case CheckOption: check = true; break;
                case RootOption: root = PathAfter(args, index++); break;
                case CatalogOption: catalogPath = PathAfter(args, index++); break;
                default: throw new ContractSchemaException($"Unknown argument '{args[index]}'. Use [--check] [--root PATH] [--catalog PATH].");
            }
        }
        root ??= RepositoryRoot();
        return (check, root, catalogPath ?? Path.Combine(root, "CrestShared", "Resources", "Localizable.xcstrings"));
    }

    /// The path after the option at an index. Another option is not a path.
    private static string PathAfter(string[] args, int index) {
        string? path = args.ElementAtOrDefault(index + 1);
        if (string.IsNullOrWhiteSpace(path) || path.StartsWith('-')) throw new ContractSchemaException($"Missing path after {args[index]}.");
        return Path.GetFullPath(path);
    }

    /// The nearest directory above the working directory that holds
    /// `CrestContracts/include`.
    private static string RepositoryRoot() {
        for (var directory = new DirectoryInfo(Environment.CurrentDirectory); directory is not null; directory = directory.Parent)
            if (Directory.Exists(Path.Combine(directory.FullName, "CrestContracts", "include"))) return directory.FullName;
        throw new ContractSchemaException("Cannot find the repository root; pass --root.");
    }

    #endregion
}
