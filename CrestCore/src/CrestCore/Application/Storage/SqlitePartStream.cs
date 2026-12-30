using CrestCore.Contracts;

namespace CrestCore.Application;

/// The bytes of one stored part, read or written in place a piece at a time,
/// so a part of any size needs no block of memory its own size. The part keeps
/// the length it was opened at. Not thread-safe, like the connection it is of.
internal sealed class SqlitePartStream : Stream {
    #region Static Variables

    /// How much a caller reads or writes at a time.
    public const int PieceBytes = 64 * 1024;

    #endregion

    #region Variables

    private readonly bool writes;
    private readonly int length;
    private nint blob;
    private int position;

    public override bool CanRead => !writes;
    public override bool CanWrite => writes;
    public override bool CanSeek => false;
    public override long Length => length;

    public override long Position {
        get => position;
        set => throw new NotSupportedException();
    }

    #endregion

    #region Constructors

    /// Takes over `blob`, an open handle SQLite answered.
    public SqlitePartStream(nint blob, bool writes) {
        this.blob = blob;
        this.writes = writes;
        length = Sqlite.sqlite3_blob_bytes(blob);
    }

    #endregion

    #region Actions - Bytes

    public override int Read(byte[] buffer, int offset, int count) => Read(buffer.AsSpan(offset, count));

    /// Throws `StorageException` when the file can't be read.
    public override int Read(Span<byte> buffer) {
        int count = Math.Min(buffer.Length, length - position);
        if (count == 0) return 0;
        Require(Sqlite.ReadBlob(blob, buffer[..count], position));
        position += count;
        return count;
    }

    public override void Write(byte[] buffer, int offset, int count) => Write(buffer.AsSpan(offset, count));

    /// Throws `StorageException` when the file can't be written, or when
    /// `buffer` goes past the end of the part.
    public override void Write(ReadOnlySpan<byte> buffer) {
        if (buffer.IsEmpty) return;
        if (buffer.Length > length - position) throw new StorageException(StorageFailure.Unavailable, "The part is longer than it was opened for.");
        Require(Sqlite.WriteBlob(blob, buffer, position));
        position += buffer.Length;
    }

    public override void Flush() { }

    public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();

    public override void SetLength(long value) => throw new NotSupportedException();

    private static void Require(int result) {
        if (result != Sqlite.Ok) throw new StorageException(SqliteFailure.ReasonFor(result), $"A stored part can't be read or written ({result})");
    }

    #endregion

    #region Mutators

    protected override void Dispose(bool disposing) {
        if (blob != 0) Sqlite.sqlite3_blob_close(blob);
        blob = 0;
        base.Dispose(disposing);
    }

    #endregion
}
