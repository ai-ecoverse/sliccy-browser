using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Domain;

using Xunit;

using static CrestCore.Tests.StorageFixtures;

namespace CrestCore.Tests;

/// Shortcut choices are device state: the device store keeps them beside the
/// session, carried once from the document an installed release kept, and a
/// change that would take another command's keys waits for the person to
/// confirm it.
public sealed class ShortcutStoreTests {
    /// One stored row of `device_shortcut`, spelled exactly as the store holds it.
    private sealed record StoredShortcutRow(string Command, string? Key, long Special, long Modifiers);

    private static List<StoredShortcutRow> StoredShortcutRows(string file) {
        Assert.Equal(Sqlite.Ok, Sqlite.sqlite3_open_v2(file, out var connection, Sqlite.OpenReadOnly, null));
        try {
            Assert.Equal(Sqlite.Ok, Sqlite.sqlite3_prepare_v2(connection,
                "SELECT command, key, special, modifiers FROM device_shortcut ORDER BY command", -1, out var statement, 0));
            var rows = new List<StoredShortcutRow>();
            while (Sqlite.sqlite3_step(statement) == Sqlite.Row)
                rows.Add(new(Sqlite.ColumnText(statement, 0), Sqlite.ColumnIsNull(statement, 1) ? null : Sqlite.ColumnText(statement, 1),
                    Sqlite.sqlite3_column_int64(statement, 2), Sqlite.sqlite3_column_int64(statement, 3)));
            Sqlite.sqlite3_finalize(statement);
            return rows;
        } finally {
            Sqlite.sqlite3_close_v2(connection);
        }
    }

    private static Dictionary<BrowserCommand, ShortcutBinding> Bindings(IReadOnlyList<Change> changes) =>
        Assert.Single(changes.OfType<ShortcutsChanged>()).Bindings.ToDictionary(binding => binding.Command);

    private static KeyCombination Typed(string character, ShortcutModifiers modifiers) => new(character, false, modifiers);

    [Fact]
    public void TheShortcutsAnInstalledReleaseKeptAreAdoptedOnceExactlyAsStored() {
        using var directory = new StorageDirectory();
        // The document as the release's encoder wrote it: a typed key, a named
        // key, a command left without keys, a command this build does not know,
        // and entries that release could not have read back.
        const string Document = """
            {"newTab":{"custom":{"_0":{"key":{"character":"é"},"modifiers":3}}},
            "previousTab":{"custom":{"_0":{"key":{"special":"f20"},"modifiers":36}}},
            "showHistory":{"unassigned":{}},
            "futureCommand":{"custom":{"_0":{"key":{"character":"q"},"modifiers":1}}},
            "findInPage":{"custom":{"_0":{"key":{"character":"ab"},"modifiers":1}}},
            "zoomIn":{"custom":{"_0":{"key":{"special":"hyper"},"modifiers":1}}},
            "zoomOut":{"removed":{}}}
            """;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            var bindings = Bindings(app.Send(new AdoptShortcuts(Encoding.UTF8.GetBytes(Document))));
            Assert.Equal(Typed("é", ShortcutModifiers.Command | ShortcutModifiers.Option), bindings[BrowserCommand.NewTab].Keys);
            Assert.True(bindings[BrowserCommand.NewTab].IsCustomized);
            Assert.Equal(new KeyCombination("f20", true, (ShortcutModifiers)36), bindings[BrowserCommand.PreviousTab].Keys);
            Assert.Null(bindings[BrowserCommand.ShowHistory].Keys);
            Assert.Equal(Typed("f", ShortcutModifiers.Command), bindings[BrowserCommand.FindInPage].Keys);
            Assert.False(bindings[BrowserCommand.FindInPage].IsCustomized);

            // A later adoption carries nothing more and publishes the bindings the store holds.
            var again = app.Send(new AdoptShortcuts(Encoding.UTF8.GetBytes("""{"newWindow":{"unassigned":{}}}""")));
            Assert.Equal(bindings.Values, Assert.Single(again.OfType<ShortcutsChanged>()).Bindings);
        }

        Assert.Equal([
            new StoredShortcutRow("futureCommand", "q", 0, 1),
            new StoredShortcutRow("newTab", "é", 0, 3),
            new StoredShortcutRow("previousTab", "f20", 1, 36),
            new StoredShortcutRow("showHistory", null, 0, 0)
        ], StoredShortcutRows(directory.InLibrary(LibraryFile.Device)));
        var (relaunched, _, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        var restored = Bindings(relaunched.Send(new AdoptShortcuts(null)));
        Assert.Equal(Typed("é", ShortcutModifiers.Command | ShortcutModifiers.Option), restored[BrowserCommand.NewTab].Keys);
        Assert.Null(restored[BrowserCommand.ShowHistory].Keys);
        Assert.True(Assert.Single(relaunched.Send(new AdoptShortcuts(null)).OfType<ShortcutsChanged>()).IsCustomized);
    }

    /// Earlier releases saved a Shift chord on a digit key by the symbol Shift
    /// types there, ⌘⇧@ for ⇧⌘2 on a US layout, while the catalog names the
    /// digit. Those chords name the digit once, unless another command holds
    /// it, and a later adoption on any layout changes nothing. Each command's
    /// chosen preference stays with it.
    [Fact]
    public void ShortcutsSavedWithAShiftedDigitSymbolNameTheDigitOnce() {
        using var directory = new StorageDirectory();
        var shift = ShortcutModifiers.Command | ShortcutModifiers.Shift;
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            app.Send(new AdoptShortcuts(null));
            app.Send(new AssignShortcut(BrowserCommand.ShowHistory, Typed("@", shift)));
            app.Send(new AssignShortcut(BrowserCommand.ShowArchive, Typed("$", shift)));
            app.Send(new AssignShortcut(BrowserCommand.ClearSiteCookies, Typed("4", shift)));
            app.Send(new ChooseShortcutPreference(BrowserCommand.ShowHistory, ShortcutPreference.PreferWebsite));
            var renamed = Bindings(app.Send(new AdoptShiftedDigitShortcuts([new("@", "2"), new("$", "4")])));
            Assert.Equal(Typed("2", shift), renamed[BrowserCommand.ShowHistory].Keys);
            Assert.Equal(ShortcutPreference.PreferWebsite, renamed[BrowserCommand.ShowHistory].Preference);
            Assert.Equal(Typed("$", shift), renamed[BrowserCommand.ShowArchive].Keys);
            Assert.Equal(Typed("4", shift), renamed[BrowserCommand.ClearSiteCookies].Keys);

            app.Send(new UnassignShortcut(BrowserCommand.ClearSiteCookies));
            var again = Bindings(app.Send(new AdoptShiftedDigitShortcuts([new("$", "4")])));
            Assert.Equal(Typed("$", shift), again[BrowserCommand.ShowArchive].Keys);
        }

        var (relaunched, _, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        relaunched.Send(new AdoptShortcuts(null));
        var restored = Bindings(relaunched.Send(new AdoptShiftedDigitShortcuts([new("$", "4")])));
        Assert.Equal(Typed("2", shift), restored[BrowserCommand.ShowHistory].Keys);
        Assert.Equal(ShortcutPreference.PreferWebsite, restored[BrowserCommand.ShowHistory].Preference);
        Assert.Equal(Typed("$", shift), restored[BrowserCommand.ShowArchive].Keys);
    }

    [Fact]
    public void KeysAnotherCommandHoldsWaitForConfirmationAndEveryChangeSurvivesARelaunch() {
        using var directory = new StorageDirectory();
        var find = Typed("f", ShortcutModifiers.Command);
        var chord = Typed("u", ShortcutModifiers.Command | ShortcutModifiers.Shift);
        {
            var (app, _, _) = DeviceApp(directory);
            using var disposal = app;
            app.Send(new AdoptShortcuts(null));
            // Taking a default's keys is refused, naming the command that holds them.
            Assert.Equal([BrowserCommand.FindInPage], Assert.IsType<ShortcutInUse>(Assert.Throws<Rejected>(() =>
                app.Send(new AssignShortcut(BrowserCommand.NewTab, find))).Rejection).Commands);
            Assert.Equal(new InvalidShortcut(Typed("t", ShortcutModifiers.None)), Assert.Throws<Rejected>(() =>
                app.Send(new AssignShortcut(BrowserCommand.NewTab, Typed("t", ShortcutModifiers.None)))).Rejection);
            // A function key types nothing, so it makes a shortcut on its own; another special key does not.
            var f12 = new KeyCombination("f12", true, ShortcutModifiers.None);
            Assert.Equal(f12, Bindings(app.Send(new AssignShortcut(BrowserCommand.ShowWebInspector, f12)))[BrowserCommand.ShowWebInspector].Keys);
            Assert.Equal(new InvalidShortcut(new KeyCombination("escape", true, ShortcutModifiers.None)), Assert.Throws<Rejected>(() =>
                app.Send(new AssignShortcut(BrowserCommand.NewTab, new KeyCombination("escape", true, ShortcutModifiers.None)))).Rejection);
            Assert.Equal(new InvalidShortcut(new KeyCombination("hyper", true, ShortcutModifiers.Command)), Assert.Throws<Rejected>(() =>
                app.Send(new ReassignShortcut(BrowserCommand.NewTab, new KeyCombination("hyper", true, ShortcutModifiers.Command))))
                .Rejection);

            var assigned = Bindings(app.Send(new AssignShortcut(BrowserCommand.NewTab, chord)));
            Assert.Equal(chord, assigned[BrowserCommand.NewTab].Keys);
            Assert.Empty(app.Send(new AssignShortcut(BrowserCommand.NewTab, chord)).OfType<ShortcutsChanged>());
            Assert.Equal([BrowserCommand.NewTab], Assert.IsType<ShortcutInUse>(Assert.Throws<Rejected>(() =>
                app.Send(new AssignShortcut(BrowserCommand.NewWindow, chord))).Rejection).Commands);

            // Confirming takes the keys from their holder, which is left without any.
            var reassigned = Bindings(app.Send(new ReassignShortcut(BrowserCommand.NewWindow, chord)));
            Assert.Equal(chord, reassigned[BrowserCommand.NewWindow].Keys);
            Assert.Null(reassigned[BrowserCommand.NewTab].Keys);
            Assert.True(reassigned[BrowserCommand.NewTab].IsCustomized);

            // Resetting one command restores its default and nothing else.
            var reset = Bindings(app.Send(new ResetShortcut(BrowserCommand.NewTab)));
            Assert.Equal(Typed("t", ShortcutModifiers.Command), reset[BrowserCommand.NewTab].Keys);
            Assert.Equal(chord, reset[BrowserCommand.NewWindow].Keys);
            Assert.Null(Bindings(app.Send(new UnassignShortcut(BrowserCommand.ShowHistory)))[BrowserCommand.ShowHistory].Keys);

            // A preference is a choice of its own; a command reserved from pages keeps Crest's.
            Assert.Equal(ShortcutPreference.UseBoth, reset[BrowserCommand.ToggleSidebar].Preference);
            var preferred = Bindings(app.Send(new ChooseShortcutPreference(BrowserCommand.ToggleSidebar, ShortcutPreference.PreferWebsite)));
            Assert.Equal(ShortcutPreference.PreferWebsite, preferred[BrowserCommand.ToggleSidebar].Preference);
            Assert.True(preferred[BrowserCommand.ToggleSidebar].IsCustomized);
            Assert.Empty(app.Send(new ChooseShortcutPreference(BrowserCommand.NewTab, ShortcutPreference.PreferWebsite))
                .OfType<ShortcutsChanged>());
            Assert.False(preferred[BrowserCommand.NewTab].ChoosesPreference);
            Assert.False(preferred[BrowserCommand.CloseTabOrWindow].RepeatsWhileHeld);
            app.Send(new ChooseShortcutRepeat(BrowserCommand.CloseTabOrWindow, RepeatsWhileHeld: true));

            // Keys a text field edits with stay the field's first, whatever the command prefers.
            var undo = Bindings(app.Send(new ReassignShortcut(BrowserCommand.ReopenClosedTab, Typed("z", ShortcutModifiers.Command))));
            Assert.Equal(ShortcutPreference.PreferWebsite, undo[BrowserCommand.ReopenClosedTab].Preference);
            Assert.False(undo[BrowserCommand.ReopenClosedTab].ChoosesPreference);
            Assert.True(undo[BrowserCommand.ReopenClosedTab].YieldsToTextEditing);
        }

        var (relaunched, _, _) = DeviceApp(directory);
        using var relaunchedDisposal = relaunched;
        var restored = Bindings(relaunched.Send(new AdoptShortcuts(null)));
        Assert.Equal(chord, restored[BrowserCommand.NewWindow].Keys);
        Assert.Null(restored[BrowserCommand.ShowHistory].Keys);
        Assert.Equal(Typed("t", ShortcutModifiers.Command), restored[BrowserCommand.NewTab].Keys);
        Assert.Equal(ShortcutPreference.PreferWebsite, restored[BrowserCommand.ToggleSidebar].Preference);
        Assert.True(restored[BrowserCommand.CloseTabOrWindow].RepeatsWhileHeld);
        Assert.Equal(ShortcutPreference.UseBoth,
            Bindings(relaunched.Send(new ResetShortcut(BrowserCommand.ToggleSidebar)))[BrowserCommand.ToggleSidebar].Preference);

        // Resetting every shortcut forgets them all, on disk too.
        var cleared = Assert.Single(relaunched.Send(new ResetShortcuts()).OfType<ShortcutsChanged>());
        Assert.False(cleared.IsCustomized);
        Assert.All(cleared.Bindings, binding => Assert.False(binding.IsCustomized));
        Assert.Empty(relaunched.Send(new ResetShortcuts()).OfType<ShortcutsChanged>());
    }

    /// Keys the Mac gives away are found by pressing them and are taken only
    /// once the person knows what had them; it keeps the rest.
    [Fact]
    public void KeysTheSystemGivesAwayAreNamedBeforeACommandTakesThem() {
        using var directory = new StorageDirectory();
        var (app, _, _) = DeviceApp(directory);
        using var disposal = app;
        app.Send(new AdoptShortcuts(null));
        var minimize = Typed("m", ShortcutModifiers.Command);
        Assert.Equal(FixedShortcut.Minimize, app.Query(new FindShortcutHolders(minimize)).Fixed);
        Assert.Equal(FixedShortcut.Minimize, Assert.IsType<ShortcutInUse>(Assert.Throws<Rejected>(() =>
            app.Send(new AssignShortcut(BrowserCommand.NewTab, minimize))).Rejection).Fixed);
        var taken = Assert.Single(app.Send(new ReassignShortcut(BrowserCommand.NewTab, minimize)).OfType<ShortcutsChanged>());
        Assert.Equal(BrowserCommand.NewTab, taken.Fixed.Single(kept => kept.Shortcut == FixedShortcut.Minimize).TakenBy);
        Assert.Equal(new ShortcutIsFixed(FixedShortcut.Quit), Assert.Throws<Rejected>(() =>
            app.Send(new ReassignShortcut(BrowserCommand.NewTab, Typed("q", ShortcutModifiers.Command)))).Rejection);
    }

    /// Resetting a command whose default keys another now holds waits for the
    /// person, and confirming takes them, so no chord ever has two holders.
    [Fact]
    public void ResettingNeverLeavesTwoCommandsHoldingOneChord() {
        using var directory = new StorageDirectory();
        var (app, _, _) = DeviceApp(directory);
        using var disposal = app;
        app.Send(new AdoptShortcuts(null));
        var newTab = Typed("t", ShortcutModifiers.Command);
        app.Send(new ReassignShortcut(BrowserCommand.ShowDownloads, newTab));
        Assert.Equal([BrowserCommand.ShowDownloads], Assert.IsType<ShortcutInUse>(Assert.Throws<Rejected>(() =>
            app.Send(new ResetShortcut(BrowserCommand.NewTab))).Rejection).Commands);
        var reclaimed = Bindings(app.Send(new ReclaimShortcut(BrowserCommand.NewTab)));
        Assert.Equal(newTab, reclaimed[BrowserCommand.NewTab].Keys);
        Assert.Null(reclaimed[BrowserCommand.ShowDownloads].Keys);

        // A row of numbers moves as one, and asks for the chords others hold.
        var numbers = new AssignNumberedShortcuts(NumberedSelectionTarget.Tab, ShortcutModifiers.Command | ShortcutModifiers.Option, false);
        app.Send(new AssignShortcut(BrowserCommand.ShowArchive, Typed("4", numbers.Modifiers)));
        Assert.Equal([BrowserCommand.ShowArchive], Assert.IsType<ShortcutInUse>(Assert.Throws<Rejected>(() => app.Send(numbers)).Rejection)
            .Commands);
        var moved = Assert.Single(app.Send(numbers with { TakesKeys = true }).OfType<ShortcutsChanged>());
        Assert.Equal(numbers.Modifiers, moved.Numbered[0].Modifiers);
        Assert.All(moved.Bindings.Where(binding => binding.Keys is not null).GroupBy(binding => binding.Keys),
            held => Assert.Single(held));
    }
}
