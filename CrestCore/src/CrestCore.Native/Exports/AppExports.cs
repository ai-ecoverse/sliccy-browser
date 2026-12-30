using System.Collections.Concurrent;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Native;

/// A byte buffer the core allocated for the caller, released with `crest_buffer_free`.
[StructLayout(LayoutKind.Sequential)]
public unsafe struct CrestBuffer {
    public byte* Bytes;
    public nuint Length;
}

public static unsafe partial class Exports {
    #region Variables

    private static readonly ConcurrentDictionary<ulong, CrestApp> Apps = new();
    /// Answers the queries that read no state, which need no app.
    private static readonly StandaloneAnswers Standalone = new();

    #endregion

    #region Actions - Native exports

    [UnmanagedCallersOnly(EntryPoint = "crest_app_create", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppCreate(byte* fingerprint, nuint length, byte* configuration, nuint configurationLength,
        ulong* app, CrestBuffer* rejection) {
        if (app == null) return CoreStatus.InvalidArgument;
        *app = 0;
        return Configured(fingerprint, length, configuration, configurationLength, rejection, settings => {
            var created = new CrestApp(settings);
            var id = checked((ulong)Interlocked.Increment(ref nextHandle));
            if (!Apps.TryAdd(id, created)) {
                created.Dispose();
                return CoreStatus.InternalError;
            }
            *app = id;
            return CoreStatus.Ok;
        });
    }

    /// Replaces the session file in the configured directory with its
    /// recovery checkpoint. No app may have the directory open.
    [UnmanagedCallersOnly(EntryPoint = "crest_app_restore", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppRestore(byte* fingerprint, nuint length, byte* configuration, nuint configurationLength,
        CrestBuffer* rejection) =>
        Configured(fingerprint, length, configuration, configurationLength, rejection, settings => {
            CrestApp.RestoreRecoveryCheckpoint(settings);
            return CoreStatus.Ok;
        });

    /// Saves what the app's session file still owes and closes it. Clear the
    /// wake callback first.
    [UnmanagedCallersOnly(EntryPoint = "crest_app_destroy", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppDestroy(ulong app) {
        try {
            if (!Apps.TryRemove(app, out var crest)) return CoreStatus.InvalidHandle;
            ForgetEngines(app);
            ForgetLoginWindows(app);
            crest.Dispose();
            return CoreStatus.Ok;
        } catch { return CoreStatus.InternalError; }
    }

    /// A desktop host frame went away. Any cleanup it had left is published
    /// to the surviving interfaces in the same format as an intent's answer.
    [UnmanagedCallersOnly(EntryPoint = "crest_desktop_frame_removed", CallConvs = [typeof(CallConvCdecl)])]
    public static int DesktopFrameRemoved(ulong app, byte* window, CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (window == null) return CoreStatus.InvalidArgument;
        if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
        var writer = new WireWriter();
        try {
            if (!Guid.TryParseExact(Marshal.PtrToStringUTF8((nint)window), "D", out var windowId))
                return CoreStatus.InvalidArgument;
            WriteChanges(writer, crest.TransientFrameRemoved(windowId));
            *output = Allocate(writer.WrittenSpan);
            return CoreStatus.Ok;
        } catch {
            return CoreStatus.InternalError;
        } finally {
            writer.Clear();
        }
    }

    /// The persisted window inventory used to reconcile native frame geometry.
    [UnmanagedCallersOnly(EntryPoint = "crest_desktop_saved_windows_for_launch_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int DesktopSavedWindowsForLaunch(ulong app, CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
        if (crest.Storage?.Device is null) return CoreStatus.InvalidState;
        var writer = new WireWriter();
        try {
            var windows = crest.Device.SavedWindowsForLaunch();
            writer.WriteCount(windows.Count);
            foreach (var window in windows) writer.WriteGuid(window);
            *output = Allocate(writer.WrittenSpan);
            return CoreStatus.Ok;
        } catch {
            return CoreStatus.InternalError;
        } finally {
            writer.Clear();
        }
    }

    /// Checks or publishes a desktop frame handoff on the browser thread.
    [UnmanagedCallersOnly(EntryPoint = "crest_desktop_handoff_page_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int DesktopHandoffPage(ulong app, byte* page, byte* source, byte* destination, int commit,
        CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
        try {
            if (!Guid.TryParseExact(Marshal.PtrToStringUTF8((nint)page), "D", out var pageId)
                || !Guid.TryParseExact(Marshal.PtrToStringUTF8((nint)source), "D", out var sourceId)
                || !Guid.TryParseExact(Marshal.PtrToStringUTF8((nint)destination), "D", out var destinationId))
                return CoreStatus.InvalidArgument;
            if (commit == 0) {
                crest.CheckShownPageHandoff(pageId, sourceId, destinationId);
                return CoreStatus.Ok;
            }
            var writer = new WireWriter();
            WriteChanges(writer, crest.CommitShownPageHandoff(pageId, sourceId, destinationId));
            *output = Allocate(writer.WrittenSpan);
            return CoreStatus.Ok;
        } catch (Rejected rejected) {
            var writer = new WireWriter();
            ContractCodec.WriteRejection(writer, rejected.Rejection);
            *output = Allocate(writer.WrittenSpan);
            return CoreStatus.Rejected;
        } catch {
            return CoreStatus.InternalError;
        }
    }

    /// The file of the finished download `download`, an identity in text, as
    /// UTF-8: the path or file address the core recorded for it, or nothing
    /// when the core holds no such download, or it has not finished or was
    /// never saved. The desktop host reads a download's file only through
    /// this, never from a path its interface names.
    [UnmanagedCallersOnly(EntryPoint = "crest_desktop_download_file_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int DesktopDownloadFile(ulong app, byte* download, CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (download == null) return CoreStatus.InvalidArgument;
        if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
        try {
            if (!Guid.TryParseExact(Marshal.PtrToStringUTF8((nint)download), "D", out var downloadId))
                return CoreStatus.InvalidArgument;
            var file = crest.FinishedDownloadFile(downloadId);
            *output = Allocate(file is null ? [] : Encoding.UTF8.GetBytes(file));
            return CoreStatus.Ok;
        } catch {
            return CoreStatus.InternalError;
        }
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_app_set_wake", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppSetWake(ulong app, delegate* unmanaged[Cdecl]<nint, void> callback, nint context) {
        try {
            if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
            var function = (nint)callback;
            crest.SetWake(function == 0 ? null : () => Wake(function, context));
            return CoreStatus.Ok;
        } catch { return CoreStatus.InternalError; }
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_app_end_turn", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppEndTurn(ulong app) {
        try {
            if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
            crest.EndTurn();
            return CoreStatus.Ok;
        } catch { return CoreStatus.InternalError; }
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_app_settle_sync", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppSettleSync(ulong app) {
        try {
            if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
            crest.SettleSync();
            return CoreStatus.Ok;
        } catch { return CoreStatus.InternalError; }
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_app_drain", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppDrain(ulong app, CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        try {
            if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
            var changes = crest.Drain();
            var writer = new WireWriter();
            WriteChanges(writer, changes);
            *output = Allocate(writer.WrittenSpan);
            return CoreStatus.Ok;
        } catch { return CoreStatus.InternalError; }
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_app_dispatch", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppDispatch(ulong app, byte* intent, nuint length, CrestBuffer* output) =>
        Call(app, intent, length, output, ContractCodec.MaximumIntentBytes, (crest, reader, writer) =>
            WriteChanges(writer, crest.Send(Finished(ContractCodec.ReadIntent(reader), reader))));

    [UnmanagedCallersOnly(EntryPoint = "crest_app_query", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppQuery(ulong app, byte* query, nuint length, CrestBuffer* output) {
        object? question = null;
        return Call(app, query, length, output, ContractCodec.MaximumQueryBytes, (crest, reader, writer) => {
            question = Finished(ContractCodec.ReadQuery(reader), reader);
            ContractCodec.WriteAnswer(writer, crest, question);
        }, () => (question as ILargeAnswerQuery)?.NoRoom);
    }

    /// The address of the app's content filter slot, for an engine binding that
    /// checks each request itself with `crest_content_filter_slot_check`, which
    /// the core's library exports beside this. The first call compiles the
    /// filter on a worker; until it is in force the slot allows every request.
    [UnmanagedCallersOnly(EntryPoint = "crest_app_content_filter_slot", CallConvs = [typeof(CallConvCdecl)])]
    public static int AppContentFilterSlot(ulong app, nint* slot) {
        if (slot == null) return CoreStatus.InvalidArgument;
        *slot = 0;
        try {
            if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
            *slot = crest.ContentFilterSlot();
            return CoreStatus.Ok;
        } catch {
            return CoreStatus.InternalError;
        }
    }

    /// Answers a query that reads no state without an app, for a host that
    /// has none yet or asks from code that holds none.
    [UnmanagedCallersOnly(EntryPoint = "crest_core_answer", CallConvs = [typeof(CallConvCdecl)])]
    public static int CoreAnswer(byte* fingerprint, nuint fingerprintLength, byte* query, nuint length, CrestBuffer* output) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (fingerprint == null && fingerprintLength != 0) return CoreStatus.InvalidArgument;
        if (fingerprintLength != (nuint)ContractCodec.Fingerprint.Length
            || !new ReadOnlySpan<byte>(fingerprint, (int)fingerprintLength).SequenceEqual(ContractCodec.Fingerprint))
            return CoreStatus.VersionMismatch;
        return Run(query, length, output, ContractCodec.MaximumQueryBytes, (reader, writer) =>
            ContractCodec.WriteAnswer(writer, Standalone, Finished(ContractCodec.ReadQuery(reader), reader)));
    }

    /// Clears the buffer's bytes before it releases them, since an answer may
    /// hold passwords the core read or wrote for the caller.
    [UnmanagedCallersOnly(EntryPoint = "crest_buffer_free", CallConvs = [typeof(CallConvCdecl)])]
    public static void BufferFree(CrestBuffer* buffer) {
        if (buffer == null) return;
        if (buffer->Bytes != null) NativeMemory.Clear(buffer->Bytes, buffer->Length);
        NativeMemory.Free(buffer->Bytes);
        *buffer = default;
    }

    #endregion

    #region Actions - Messages

    /// Checks the schema fingerprint, decodes one `AppConfiguration` and runs
    /// `body` with it, answering the encoded rejection with REJECTED.
    private static int Configured(byte* fingerprint, nuint length, byte* configuration, nuint configurationLength,
        CrestBuffer* rejection, Func<AppConfiguration, int> body) {
        if (rejection == null) return CoreStatus.InvalidArgument;
        *rejection = default;
        if (fingerprint == null && length != 0 || configuration == null && configurationLength != 0) return CoreStatus.InvalidArgument;
        if (configurationLength > MessageLimitAttribute.DefaultBytes) return CoreStatus.LimitExceeded;
        try {
            if (length != (nuint)ContractCodec.Fingerprint.Length
                || !new ReadOnlySpan<byte>(fingerprint, (int)length).SequenceEqual(ContractCodec.Fingerprint))
                return CoreStatus.VersionMismatch;
            var reader = new WireReader(new ReadOnlySpan<byte>(configuration, (int)configurationLength).ToArray());
            var settings = Finished(ContractCodec.ReadAppConfiguration(reader), reader);
            try {
                return body(settings);
            } catch (Rejected refused) {
                var writer = new WireWriter();
                ContractCodec.WriteRejection(writer, refused.Rejection);
                *rejection = Allocate(writer.WrittenSpan);
                return CoreStatus.Rejected;
            }
        } catch (WireFormatException) {
            return CoreStatus.InvalidMessage;
        } catch {
            return CoreStatus.InternalError;
        }
    }

    /// Decodes one message, runs it and hands the caller the encoded answer, or
    /// the encoded rejection with REJECTED. A message longer than its type's
    /// limit, which its leading tag names, is refused before it is read.
    private static int Call(ulong app, byte* input, nuint length, CrestBuffer* output, Func<int, int> maximumBytes,
        Action<CrestApp, WireReader, WireWriter> run, Func<Rejection?>? noRoom = null) {
        if (output == null) return CoreStatus.InvalidArgument;
        *output = default;
        if (!Apps.TryGetValue(app, out var crest)) return CoreStatus.InvalidHandle;
        return Run(input, length, output, maximumBytes, (reader, writer) => run(crest, reader, writer), noRoom);
    }

    /// Decodes one message and runs it, as `Call` does, without an app. The
    /// core's copies of the message and its answer are cleared once the
    /// caller holds the answer, since either may hold passwords. `noRoom` is
    /// what a message whose answer the device has no memory for is refused
    /// with; one without it stops the app, as any other fault does.
    internal static int Run(byte* input, nuint length, CrestBuffer* output, Func<int, int> maximumBytes, Action<WireReader, WireWriter> run,
        Func<Rejection?>? noRoom = null) {
        if (input == null && length != 0) return CoreStatus.InvalidArgument;
        int tag = WireReader.PeekTag(new ReadOnlySpan<byte>(input, (int)Math.Min(length, (nuint)WireReader.MaximumTagBytes)));
        if (length > (nuint)maximumBytes(tag)) return CoreStatus.LimitExceeded;
        byte[] message = new ReadOnlySpan<byte>(input, (int)length).ToArray();
        var writer = new WireWriter();
        try {
            var reader = new WireReader(message);
            try {
                run(reader, writer);
                *output = Allocate(writer.WrittenSpan);
                return CoreStatus.Ok;
            } catch (Rejected rejected) {
                return Refuse(rejected.Rejection, output);
            } catch (OutOfMemoryException) when (noRoom?.Invoke() is { } refusal) {
                return Refuse(refusal, output);
            }
        } catch (WireFormatException) {
            return CoreStatus.InvalidMessage;
        } catch {
            return CoreStatus.InternalError;
        } finally {
            Array.Clear(message);
            writer.Clear();
        }
    }

    private static int Refuse(Rejection rejection, CrestBuffer* output) {
        var writer = new WireWriter();
        ContractCodec.WriteRejection(writer, rejection);
        *output = Allocate(writer.WrittenSpan);
        return CoreStatus.Rejected;
    }

    private static void Wake(nint callback, nint context) => ((delegate* unmanaged[Cdecl]<nint, void>)callback)(context);

    private static void WriteChanges(WireWriter writer, IReadOnlyList<Change> changes) {
        writer.WriteCount(changes.Count);
        foreach (var change in changes) ContractCodec.WriteChange(writer, change);
    }

    /// A decoded message must use every byte it arrived with.
    private static T Finished<T>(T message, WireReader reader) {
        reader.EnsureEnd();
        return message;
    }

    private static CrestBuffer Allocate(ReadOnlySpan<byte> bytes) {
        var memory = (byte*)NativeMemory.Alloc((nuint)Math.Max(bytes.Length, 1));
        bytes.CopyTo(new Span<byte>(memory, bytes.Length));
        return new CrestBuffer { Bytes = memory, Length = (nuint)bytes.Length };
    }

    #endregion
}
