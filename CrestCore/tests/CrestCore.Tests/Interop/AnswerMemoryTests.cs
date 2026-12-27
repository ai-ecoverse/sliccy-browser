using CrestCore.Application;
using CrestCore.Contracts;
using CrestCore.Native;

using Xunit;

namespace CrestCore.Tests;

/// What the boundary answers when the device has no memory for an answer.
public sealed unsafe class AnswerMemoryTests {
    #region Tests

    [Fact]
    public void ARuleListTheDeviceHasNoMemoryForIsRefusedRatherThanReportedAsAFault() {
        ILargeAnswerQuery source = new ContentRuleListSource("list");
        var (status, bytes) = RunOutOfMemory(() => source.NoRoom);
        Assert.Equal(CoreStatus.Rejected, status);
        var reader = new WireReader(bytes);
        Assert.Equal(new ContentRuleListUnavailable("list"), ContractCodec.ReadRejection(reader));
        reader.EnsureEnd();
    }

    [Fact]
    public void AMessageThatNamesNoRefusalStillReportsTheFault() {
        Assert.Equal(CoreStatus.InternalError, RunOutOfMemory(null).Status);
        Assert.Equal(CoreStatus.InternalError, RunOutOfMemory(() => null).Status);
    }

    #endregion

    #region Actions - Running

    /// Runs a message whose answer runs out of memory once part of it is written.
    private static (int Status, byte[] Bytes) RunOutOfMemory(Func<Rejection?>? noRoom) {
        CrestBuffer buffer = default;
        byte message = 0;
        int status = Exports.Run(&message, 1, &buffer, _ => 1, (_, writer) => {
            writer.WriteString("part of the answer");
            throw new OutOfMemoryException();
        }, noRoom);
        var bytes = buffer.Bytes == null ? [] : new ReadOnlySpan<byte>(buffer.Bytes, (int)buffer.Length).ToArray();
        ((delegate* unmanaged[Cdecl]<CrestBuffer*, void>)&Exports.BufferFree)(&buffer);
        return (status, bytes);
    }

    #endregion
}
