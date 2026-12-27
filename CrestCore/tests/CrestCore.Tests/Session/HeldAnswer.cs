using System.Reflection;
using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Native;

using Xunit;

namespace CrestCore.Tests;

/// A question's answer as a platform holds it: the bytes that cross to the
/// platform, or the refusal, asked again only when a change the question names
/// in `[RefreshedBy]` arrives.
internal sealed class HeldAnswer {
    #region Variables

    private readonly CrestApp app;
    private readonly object question;
    private readonly IReadOnlyList<Type> refreshes;
    private byte[] answer;

    /// The question's type.
    public Type Question => question.GetType();

    /// Whether a change has altered the answer since it was first held.
    public bool HasMoved { get; private set; }

    #endregion

    #region Constructors

    public HeldAnswer(CrestApp app, object question) {
        this.app = app;
        this.question = question;
        refreshes = Question.GetCustomAttribute<RefreshedByAttribute>()!.Changes;
        answer = Ask();
    }

    #endregion

    #region Actions - Following

    /// Asks again after `changes`, the batch a platform just applied, and
    /// fails when the answer moved though the question names none of them,
    /// since a platform would go on showing the old one.
    public void Follow(IReadOnlyList<Change> changes) {
        var now = Ask();
        if (now.AsSpan().SequenceEqual(answer)) return;
        var arrived = changes.Select(change => change.GetType()).Distinct().ToArray();
        Assert.True(arrived.Any(refreshes.Contains),
            $"{question} moved, and its [RefreshedBy] names none of {string.Join(", ", arrived.Select(type => type.Name))}.");
        answer = now;
        HasMoved = true;
    }

    private byte[] Ask() {
        var writer = new WireWriter();
        try {
            ContractCodec.WriteAnswer(writer, app, question);
        } catch (Rejected refused) {
            return Encoding.UTF8.GetBytes(refused.Rejection.ToString()!);
        }
        return writer.WrittenSpan.ToArray();
    }

    #endregion
}
