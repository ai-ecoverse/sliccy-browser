using System.Text;

using CrestCore.Application;

namespace CrestCore.Contracts;

/// `Address` on one line, as a list of addresses shows it: its name, first
/// street line and city, the city written as its country writes it. It reads
/// nothing the app holds.
[HoldsSecrets]
public sealed record AddressLine(AddressRecord Address) : StandaloneQuery<string> {
    #region Variables

    internal override bool AnsweredUnderLock => false;

    #endregion

    #region Actions - Answering

    internal override string Answer(StandaloneContext context) => AddressPresentation.OneLine(Address);

    #endregion

    #region Actions - Text

    public override string ToString() {
        var text = new StringBuilder("AddressLine { ");
        PrintMembers(text);
        return text.Append(" }").ToString();
    }

    /// The members that name no secret.
    protected override bool PrintMembers(StringBuilder builder) {
        builder.Append("Address = <redacted>");
        return true;
    }

    #endregion
}
