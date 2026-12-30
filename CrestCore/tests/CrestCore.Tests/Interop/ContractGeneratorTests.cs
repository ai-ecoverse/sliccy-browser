using CrestCore.Contracts;
using CrestCore.Generator;
using CrestCore.Native;
using CrestCore.Tests.GeneratorFixtures;

using Xunit;

namespace CrestCore.Tests;

/// What the generator refuses to load, how it reads placeholders and the
/// catalog's plurals, which changes refresh a query, and how an unknown tag
/// fails. The code it emits is compiled by the apps that use it.
public sealed class ContractGeneratorTests {
    #region Actions - Localized Formats and Text Unions

    [Theory]
    [InlineData(typeof(TripleTextSet))]
    [InlineData(typeof(ThreeSlotMixedSet))]
    [InlineData(typeof(PositionalPlaceholderSet))]
    [InlineData(typeof(UnknownPlaceholderSet))]
    [InlineData(typeof(PlainWithCountPlaceholderSet))]
    [InlineData(typeof(IsFormatMissingPlaceholderSet))]
    [InlineData(typeof(IsFormatWithTextPlaceholderSet))]
    [InlineData(typeof(ConflictingFlagsSet))]
    public void LocalizedFormatValidationRejectsInvalidPlaceholderShapes(Type invalidSet) {
        Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([invalidSet]));
    }

    [Fact]
    public void PlaceholderGrammarAcceptsTwoSlotAndMixedFormats() {
        var schema = ContractSchema.Load([typeof(RichLabel)]);
        var set = Assert.Single(schema.Sets, candidate => candidate.Type == typeof(RichLabel));
        int textIndex = set.Properties.ToList().FindIndex(property => property.Name == nameof(RichLabel.Text));
        var formats = set.Members.ToDictionary(
            member => member.Name,
            member => ((LocalizedText)member.Values[textIndex]!).Format);

        Assert.Equal(LocalizedFormat.Plain, formats[nameof(RichLabel.Today)]);
        Assert.Equal(LocalizedFormat.Count, formats[nameof(RichLabel.PinTabs)]);
        Assert.Equal(LocalizedFormat.Text, formats[nameof(RichLabel.Remaining)]);
        Assert.Equal(LocalizedFormat.TextPair, formats[nameof(RichLabel.BytesOfTotal)]);
        Assert.Equal(LocalizedFormat.CountPair, formats[nameof(RichLabel.MatchesOfTotal)]);
        Assert.Equal(LocalizedFormat.TextAndCount, formats[nameof(RichLabel.HistoryVisits)]);
        Assert.Equal(LocalizedFormat.CountAndText, formats[nameof(RichLabel.MoveCountTo)]);
    }

    [Theory]
    [InlineData(typeof(PlainOnCountOnlyTitle), typeof(BadPlainCase))]
    [InlineData(typeof(CountOnPlainOnlyTitle), typeof(BadCountCase))]
    [InlineData(typeof(NamedOnPlainOnlyTitle), typeof(BadNamedCase))]
    [InlineData(typeof(UnsupportedShapeTitle), typeof(BadShapeCase))]
    [InlineData(typeof(TextAndVisitorTitle), typeof(TextAndVisitorCase))]
    [InlineData(typeof(MissingDateStyleTitle), typeof(MissingDateStyleCase))]
    [InlineData(typeof(MissingByteSizeStyleTitle), typeof(MissingByteSizeStyleCase))]
    [InlineData(typeof(MissingDurationStyleTitle), typeof(MissingDurationStyleCase))]
    [InlineData(typeof(MissingNumberStyleTitle), typeof(MissingNumberStyleCase))]
    [InlineData(typeof(MissingJoinStyleTitle), typeof(MissingJoinStyleCase))]
    [InlineData(typeof(SourceOnStyleTitle), typeof(SourceOnDateCase))]
    [InlineData(typeof(CrossUnionTitle), typeof(CrossUnionCase))]
    [InlineData(typeof(TwoTextOnSingleSlotTitle), typeof(BadTwoTextCase))]
    public void TextUnionSchemaValidationRejectsMismatchedCaseShapes(Type root, Type member) {
        var types = root == typeof(CrossUnionTitle)
            ? new[] { root, member, typeof(SettingsHeading), typeof(SettingsLiteralHeading) }
            : new[] { root, member };
        Assert.Throws<ContractSchemaException>(() => ContractSchema.Load(types));
    }

    [Fact]
    public void ShapeRecognitionRejectsUnmatchedAndAmbiguousCases() {
        var unmatched = Assert.Throws<ContractSchemaException>(() =>
            ContractSchema.Load([typeof(UnsupportedShapeTitle), typeof(BadShapeCase)]));
        Assert.Contains("UnsupportedShapeTitle.BadShapeCase", unmatched.Message, StringComparison.Ordinal);
        foreach (var shape in ContractSchema.TextShapes) {
            Assert.Contains(shape.Name, unmatched.Message, StringComparison.Ordinal);
        }

        // Overlapping shape rules must fail with the case name and every conflicting shape.
        var schema = ContractSchema.Load([typeof(SettingsHeading), typeof(SettingsLiteralHeading)]);
        var root = schema.Roots.Single(candidate => candidate.Type == typeof(SettingsHeading));
        var member = Assert.Single(schema.Members(root));
        var overlapping = new List<TextCaseShape> {
            new("first-literal", "(string)", (fields, _) => fields.Count == 1, (_, _, _, _, _) => new LiteralTextCase(member)),
            new("second-literal", "(string)", (fields, _) => fields.Count == 1, (_, _, _, _, _) => new LiteralTextCase(member))
        };
        var ambiguous = Assert.Throws<ContractSchemaException>(() =>
            ContractSchema.SelectTextShape(overlapping, root, member, "SettingsHeading.SettingsLiteralHeading"));
        Assert.Contains("SettingsHeading.SettingsLiteralHeading", ambiguous.Message, StringComparison.Ordinal);
        Assert.Contains("first-literal", ambiguous.Message, StringComparison.Ordinal);
        Assert.Contains("second-literal", ambiguous.Message, StringComparison.Ordinal);

        // Every case of the full fixture matches exactly one production shape.
        var fullSchema = LoadRichTextSchema();
        var richRoot = fullSchema.Roots.Single(candidate => candidate.Type == typeof(RichText));
        foreach (var richMember in fullSchema.Members(richRoot)) {
            int matchCount = ContractSchema.TextShapes.Count(shape => shape.Matches(richMember.Record.Fields, richRoot));
            Assert.Equal(1, matchCount);
        }
    }

    [Fact]
    public void PlatformSentMessageCannotHoldATextResolvingUnion() {
        Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([
            typeof(SettingsHeading),
            typeof(SettingsPlainHeading),
            typeof(SentTextIntent)
        ]));
    }

    [Fact]
    public void PageRequestAnswerCannotHoldATextResolvingUnion() {
        var error = Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([
            typeof(RichText),
            typeof(RichLiteralText),
            typeof(BadPageTextRequest)
        ]));
        Assert.Contains("PageRequest answer", error.Message, StringComparison.Ordinal);
    }

    #endregion

    #region Actions - Sensitive fields

    [Fact]
    public void SensitiveRecordsRequireAnExplicitDescription() {
        var error = Assert.Throws<ContractSchemaException>(() =>
            ContractSchema.Load([typeof(SensitiveFixtureCase), typeof(MissingSensitiveDescription)]));
        Assert.Contains(nameof(MissingSensitiveDescription), error.Message, StringComparison.Ordinal);
        Assert.Contains("override ToString and redact", error.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void SensitivePropertiesAreConcealedOnRecordsAndNestedUnionCases() {
        var schema = ContractSchema.Load([
            typeof(SensitiveFixtureCase), typeof(SensitiveFixtureAnswer), typeof(SensitiveFixtureEnvelope)
        ]);

        string swift = SwiftEmitter.EmitContracts(schema);
        string ts = TypeScriptEmitter.Emit(schema);
        foreach (string name in new[] {
            nameof(SensitiveFixtureValue), nameof(SensitiveFixtureAnswer) }) {
            Assert.Contains($"extension {name}: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable", swift,
                StringComparison.Ordinal);
        }
        Assert.Contains("\"secret\": \"<redacted>\"", swift, StringComparison.Ordinal);
        Assert.Contains("hideSensitiveProperty(value, \"secret\", fields.secret);", ts, StringComparison.Ordinal);
        Assert.Contains("fields.values.map(item => protectSensitiveFixtureValue({ ...item }, item))", ts, StringComparison.Ordinal);
        Assert.Contains("fields.answer.$kind === \"SensitiveFixtureAnswer\"", ts, StringComparison.Ordinal);
    }

    #endregion

    #region Actions - Dispatch on Fixed Sets

    /// A member an open set gains at run time would have no method to call.
    [Theory]
    [InlineData(typeof(OpenVisitorSet))]
    [InlineData(typeof(OpenPerformerSet))]
    public void AnOpenSetHasNeitherAVisitorNorAPerformer(Type openSet) {
        Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([openSet]));
    }

    #endregion

    #region Actions - String Catalog

    [Fact]
    public void StringCatalogParsesDirectAndSubstitutionPluralsWithoutChangingFingerprints() {
        var originalCatalog = StringCatalog.Parse("""
            {
              "sourceLanguage": "en",
              "strings": {
                "Pin %lld Tabs": {
                  "localizations": {
                    "en": {
                      "variations": {
                        "plural": {
                          "one": { "stringUnit": { "state": "translated", "value": "Pin Tab" } },
                          "other": { "stringUnit": { "state": "translated", "value": "Pin %lld Tabs" } }
                        }
                      }
                    }
                  }
                },
                "Delete “%@” and its %lld Sub-Spaces?": {
                  "localizations": {
                    "en": {
                      "stringUnit": { "state": "translated", "value": "Delete “%1$@” and its %2$#@subSpaces@?" },
                      "substitutions": {
                        "subSpaces": {
                          "argNum": 2,
                          "formatSpecifier": "lld",
                          "variations": {
                            "plural": {
                              "one": { "stringUnit": { "state": "translated", "value": "Sub-Space" } },
                              "other": { "stringUnit": { "state": "translated", "value": "%arg Sub-Spaces" } }
                            }
                          }
                        }
                      }
                    }
                  }
                },
                "Duplicate %lld Tabs": {}
              }
            }
            """);
        var mutatedCatalog = StringCatalog.Parse("""
            {
              "sourceLanguage": "en",
              "strings": {
                "Pin %lld Tabs": {
                  "localizations": {
                    "en": {
                      "variations": {
                        "plural": {
                          "one": { "stringUnit": { "state": "translated", "value": "Pin Single Tab" } },
                          "other": { "stringUnit": { "state": "translated", "value": "Pin %lld Tabs" } }
                        }
                      }
                    }
                  }
                }
              }
            }
            """);

        var subPlurals = originalCatalog.EnglishPlurals("Delete “%@” and its %lld Sub-Spaces?");
        Assert.NotNull(subPlurals);
        Assert.Equal("Delete “%1$@” and its Sub-Space?", subPlurals["one"]);
        Assert.Equal("Delete “%1$@” and its %2$lld Sub-Spaces?", subPlurals["other"]);
        Assert.Equal(2, originalCatalog.EnglishPluralArgument("Delete “%@” and its %lld Sub-Spaces?"));
        Assert.Null(originalCatalog.EnglishPlurals("Duplicate %lld Tabs"));

        // Schema canonical form and engine canonical form are independent of the catalog,
        // while TypeScript output reflects catalog edits so `--check` fails on drift.
        var schema = ContractSchema.Load(typeof(Intent).Assembly);
        string tsOriginal = TypeScriptEmitter.Emit(schema, originalCatalog);
        string tsMutated = TypeScriptEmitter.Emit(schema, mutatedCatalog);
        Assert.NotEqual(tsOriginal, tsMutated);
        Assert.Contains("one: \"Pin Tab\"", tsOriginal, StringComparison.Ordinal);
        Assert.Contains("one: \"Pin Single Tab\"", tsMutated, StringComparison.Ordinal);
    }

    #endregion

    #region Actions - Unknown Tags and Wire Round-Trips

    [Fact]
    public void UnknownUnionTagThrowsInCoreCodecAndEmittedDecoders() {
        var unknownTag = AppClient.Encode(writer => writer.WriteTag(999));

        Assert.Throws<WireFormatException>(() => ContractCodec.ReadPlatformAction(new WireReader(unknownTag)));
        Assert.Throws<WireFormatException>(() => ContractCodec.ReadMenuRow(new WireReader(unknownTag)));
        Assert.Throws<WireFormatException>(() => ContractCodec.ReadMenuIcon(new WireReader(unknownTag)));
        Assert.Throws<WireFormatException>(() => ContractCodec.ReadMenuTitle(new WireReader(unknownTag)));
        Assert.Throws<WireFormatException>(() => ContractCodec.ReadMenuChoice(new WireReader(unknownTag)));

        // Round-trip representative base records through the generated C# codec.
        var inspector = new ShowWebInspectorPanel(Guid.NewGuid(), InspectorPanel.Network);
        var inspectorBytes = AppClient.Encode(writer => ContractCodec.WritePlatformAction(writer, inspector));
        var inspectorReader = new WireReader(inspectorBytes);
        Assert.Equal(inspector, ContractCodec.ReadPlatformAction(inspectorReader));
        inspectorReader.EnsureEnd();

        var noteRow = new MenuNoteRow(MenuLabel.TabsSelected.WithCount(3), new SymbolMenuIcon("checkmark.circle.fill"));
        var rowBytes = AppClient.Encode(writer => ContractCodec.WriteMenuRow(writer, noteRow));
        var rowReader = new WireReader(rowBytes);
        Assert.Equal(noteRow, ContractCodec.ReadMenuRow(rowReader));
        rowReader.EnsureEnd();

        // Generated Swift and TypeScript decoders throw on unknown tags.
        var schema = ContractSchema.Load(typeof(Intent).Assembly);
        string swiftCodec = SwiftEmitter.EmitCodec(schema);
        string ts = TypeScriptEmitter.Emit(schema);
        foreach (string root in new[] { "PlatformAction", "MenuRow", "MenuIcon", "MenuTitle", "MenuChoice" }) {
            Assert.Contains($"throw WireError.malformed(\"Unknown {root} tag \\(tag)\")", swiftCodec, StringComparison.Ordinal);
            Assert.Contains($"throw new Error(`Unknown {root} tag ${{tag}}.`);", ts, StringComparison.Ordinal);
        }
    }

    #endregion

    #region Actions - Query Refresh

    [Theory]
    [InlineData(typeof(RefreshedByIntent), "concrete Query")]
    [InlineData(typeof(RefreshedByNonChangeQuery), "concrete Change")]
    [InlineData(typeof(RefreshedByAbstractChangeQuery), "concrete Change")]
    [InlineData(typeof(RefreshedByDuplicateQuery), "more than once")]
    [InlineData(typeof(RefreshedByEmptyQuery), "at least one Change")]
    [InlineData(typeof(RefreshedByStandaloneQuery), "standalone query")]
    public void RefreshedByValidationRejectsMisuses(Type invalidType, string expectedFragment) {
        var error = Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([
            invalidType,
            typeof(SampleRefreshChangeA),
            typeof(SampleRefreshChangeB)
        ]));
        Assert.Contains(invalidType.Name, error.Message, StringComparison.Ordinal);
        Assert.Contains(expectedFragment, error.Message, StringComparison.Ordinal);
    }

    /// A query that declares its changes is asked again for those alone, a
    /// standalone one never is, and one that declares nothing always is. An
    /// answer that stops refreshing looks right until something changes.
    [Fact]
    public void OnlyTheChangesAQueryDeclaresRefreshIt() {
        string ts = TypeScriptEmitter.Emit(ContractSchema.Load([
            typeof(SampleRefreshChangeA),
            typeof(SampleRefreshChangeB),
            typeof(SampleDeclaredQuery),
            typeof(SampleUndeclaredQuery),
            typeof(SampleStandaloneQuery)
        ]));

        Assert.Contains("SampleDeclaredQuery: Object.freeze({ SampleRefreshChangeA: true, SampleRefreshChangeB: true }),", ts,
            StringComparison.Ordinal);
        Assert.Contains("SampleStandaloneQuery: noQueryRefreshChanges,", ts, StringComparison.Ordinal);
        Assert.Contains("SampleUndeclaredQuery: null,", ts, StringComparison.Ordinal);
    }

    #endregion

    #region Actions - Sent Unions

    [Theory]
    [InlineData(typeof(SendDirectResolvedUnion), typeof(DirectResolvedUnion), typeof(DirectResolvedCase), "DirectFolder")]
    [InlineData(typeof(QueryNestedResolvedUnion), typeof(NestedResolvedUnion), typeof(NestedResolvedCase), "Entries")]
    [InlineData(typeof(SendSelfResolvedUnion), typeof(SelfResolvedUnion), typeof(SelfResolvedCase), "SelfResolvedUnion.SelfResolvedCase")]
    public void ASentUnionHoldingWhatTheCoreResolvesIsRejected(Type sender, Type union, Type member, string named) {
        var error = Assert.Throws<ContractSchemaException>(() => ContractSchema.Load([union, member, sender]));
        Assert.Contains(union.Name, error.Message, StringComparison.Ordinal);
        Assert.Contains(member.Name, error.Message, StringComparison.Ordinal);
        Assert.Contains(named, error.Message, StringComparison.Ordinal);
        Assert.Contains("seeds do not pass through unions yet", error.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void ReceivedUnionHoldingResolvedRecordIsAllowed() {
        var schema = ContractSchema.Load([
            typeof(ReceivedResolvedUnion),
            typeof(ReceivedResolvedCase),
            typeof(QueryReceivedResolvedUnion)
        ]);
        Assert.Contains(schema.Roots, root => root.Name == nameof(ReceivedResolvedUnion));
    }

    #endregion

    #region Actions - Fixtures

    private static ContractSchema LoadRichTextSchema() => ContractSchema.Load([
        typeof(RichText),
        typeof(RichLiteralText),
        typeof(RichPlainText),
        typeof(RichNullablePlainText),
        typeof(RichCountText),
        typeof(RichNullableCountText),
        typeof(RichOneText),
        typeof(RichNullableOneText),
        typeof(RichTwoText),
        typeof(RichTextAndCountText),
        typeof(RichCountAndTextText),
        typeof(RichCountPairText),
        typeof(RichDateText),
        typeof(RichByteSizeText),
        typeof(RichDurationText),
        typeof(RichNumberText),
        typeof(RichJoinedText)
    ]);

    #endregion
}
