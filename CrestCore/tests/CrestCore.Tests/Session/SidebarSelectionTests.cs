using CrestCore.Contracts;

using Xunit;

using static CrestCore.Tests.JournalContractFixtures;

namespace CrestCore.Tests;

/// How clicks and arrow keys take rows of a sidebar, which every platform asks.
public sealed class SidebarSelectionTests : IDisposable {
    #region Static Variables

    private static readonly CarryRowId First = Tab(1), Second = Tab(2), Third = Tab(3), Fourth = Tab(4);

    #endregion

    #region Variables

    private readonly TestDevice device = new(SessionOf(SpaceOf(Fixed(3_600), Fixed(3_601))));

    #endregion

    #region Actions - Fixture

    private static CarryRowId Tab(int id) => new(SidebarRowKind.Tab, Fixed(3_610 + id));

    private static SelectableRow[] Rows(params CarryRowId[][] rows) => [.. rows.Select(row => new SelectableRow(row))];

    private SidebarSelection Stepped(SelectableRow[] rows, CarryRowId? shown, SidebarSelection? from, params SelectionStep[] steps) =>
        steps.Aggregate(from ?? new([], null, null, false, null),
            (current, step) => device.Query(new StepSidebarSelection(rows, current, step, shown)));

    public void Dispose() => device.Dispose();

    #endregion

    #region Tests

    [Fact]
    public void ARangeDoesNotBringBackPartOfASplitThatChanged() {
        var before = Stepped(Rows([First], [Second], [Third], [Fourth]), null, null,
            new PickRow(First, Toggles: true, Extends: false), new PickRow(Third, Toggles: true, Extends: false),
            new PickRow(Fourth, Toggles: true, Extends: true));
        Assert.Equal([First, Third, Fourth], before.Picked);

        var joined = Stepped(Rows([First, Second], [Third], [Fourth]), null, before, new PickRow(Third, Toggles: true, Extends: true));

        Assert.Equal([Third], joined.Picked);
    }

    /// A plain click only marks the tab it showed. Once another tab shows, a
    /// Command click takes its own row alone and a Shift click grows from the
    /// shown tab.
    [Fact]
    public void AMarkLeftOnATabThatNoLongerShowsIsForgotten() {
        var rows = Rows([First], [Second], [Third], [Fourth]);
        var marked = Stepped(rows, First, null, new PickRow(First, Toggles: false, Extends: false));

        Assert.Equal([First, Fourth], Stepped(rows, First, marked, new PickRow(Fourth, Toggles: true, Extends: false)).Picked);
        Assert.Equal([Fourth], Stepped(rows, Third, marked, new PickRow(Fourth, Toggles: true, Extends: false)).Picked);
        Assert.Equal([Third, Fourth], Stepped(rows, Third, marked, new PickRow(Fourth, Toggles: false, Extends: true)).Picked);
    }

    #endregion
}
