using CrestCore.Contracts;

using Xunit;

namespace CrestCore.Tests;

/// The design token families the platforms look up by name.
public sealed class DesignTokenTests {
    #region Actions - Invariants

    [Fact]
    public void EveryDesignTokenFamilyHasUniqueNamesAndRoundTripsLookup() {
        AssertFamily(DesignRadius.All, member => member.Name, DesignRadius.Named);
        AssertFamily(DesignSpacing.All, member => member.Name, DesignSpacing.Named);
        AssertFamily(DesignOpacity.All, member => member.Name, DesignOpacity.Named);
        AssertFamily(DesignLayout.All, member => member.Name, DesignLayout.Named);
        AssertFamily(DesignBrandPalette.All, member => member.Name, DesignBrandPalette.Named);
        AssertFamily(DesignBrandTheme.All, member => member.Name, DesignBrandTheme.Named);
        AssertFamily(StatusTone.All, member => member.Name, StatusTone.Named);
        AssertFamily(DesignTypography.All, member => member.Name, DesignTypography.Named);
        AssertFamily(DesignMotionEase.All, member => member.Name, DesignMotionEase.Named);
        AssertFamily(DesignMotion.All, member => member.Name, DesignMotion.Named);
    }

    private static void AssertFamily<T>(IReadOnlyList<T> all, Func<T, string> nameOf, Func<string?, T?> lookup)
        where T : class {
        Assert.NotEmpty(all);
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var member in all) {
            string name = nameOf(member);
            Assert.False(string.IsNullOrWhiteSpace(name));
            Assert.True(seen.Add(name), $"Duplicate name {name} in {typeof(T).Name}.");
            Assert.Same(member, lookup(name));
        }
    }

    #endregion
}
