using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Serialization;

using CrestCore.Application;

namespace CrestCore.Native;

public static unsafe partial class Exports {
    #region Actions - Native password files

    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_file_space_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostLoginFileSpace(ulong handle, byte* space, int importing, CrestBuffer* result) {
        if (result == null || space == null) return CoreStatus.InvalidArgument;
        *result = default;
        return OnLoginWindow(handle, window => {
            if (window.Management.FileSpace(LoginGuid(space), importing != 0) is not { } target) return CoreStatus.Empty;
            *result = Allocate(JsonSerializer.SerializeToUtf8Bytes(target, LoginFileJson.Default.LoginFileSpace));
            return CoreStatus.Ok;
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_export_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostLoginExport(ulong handle, byte* space, byte* profile, byte* selection, nuint length, nint target,
        delegate* unmanaged[Cdecl]<nint, byte*, nuint, int> sink) {
        if (space == null || profile == null || sink == null) return CoreStatus.InvalidArgument;
        return OnLoginWindow(handle, window => {
            if (ReadLoginSelection(selection, length) is not { } request || request.Space != LoginGuid(space)) return CoreStatus.InvalidMessage;
            var file = window.Management.Export(request.Space, LoginGuid(profile),
                [.. request.Records.Select(record => record.ToRevision())]);
            if (file is null) return CoreStatus.InvalidState;
            try {
                fixed (byte* contents = file.Contents) return sink(target, contents, (nuint)file.Contents.Length);
            } finally {
                CryptographicOperations.ZeroMemory(file.Contents);
            }
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_import_preview_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostLoginImportPreview(ulong handle, byte* space, byte* profile, byte* contents, nuint size, CrestBuffer* result) {
        if (result == null || space == null || profile == null || size > CredentialFile.MaximumBytes + 1u
            || contents == null && size != 0) return CoreStatus.InvalidArgument;
        *result = default;
        return OnLoginWindow(handle, window => {
            byte[] document = new ReadOnlySpan<byte>(contents, (int)size).ToArray();
            try {
                var preview = window.Management.PreviewImport(LoginGuid(space), LoginGuid(profile), document);
                if (preview is null) return CoreStatus.Empty;
                *result = Allocate(JsonSerializer.SerializeToUtf8Bytes(preview, LoginFileJson.Default.LoginImportPreview));
                return CoreStatus.Ok;
            } finally {
                CryptographicOperations.ZeroMemory(document);
            }
        });
    }

    /// Sends the reviewed values only to the host's synchronous native panel.
    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_import_compare_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostLoginImportCompare(ulong handle, byte* review, int accountRow, nint target,
        delegate* unmanaged[Cdecl]<nint, int, int, byte*, nuint, int> sink) {
        if (review == null || accountRow <= 0 || sink == null) return CoreStatus.InvalidArgument;
        return OnLoginWindow(handle, window => {
            var status = window.Management.CompareImport(LoginGuid(review), accountRow, (index, count, password) => {
                fixed (byte* value = password) {
                    return sink(target, index, count, value, (nuint)password.Length) == CoreStatus.Ok
                        ? LoginVaultStatus.Success : LoginVaultStatus.Cancelled;
                }
            });
            return ManagementReply(status);
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_import_commit_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostLoginImportCommit(ulong handle, byte* review, byte* rows, nuint length, CrestBuffer* result) {
        if (result == null || review == null || rows == null || length is 0 or > MaximumLoginSelectionBytes)
            return CoreStatus.InvalidArgument;
        *result = default;
        return OnLoginWindow(handle, window => {
            var choices = JsonSerializer.Deserialize(new ReadOnlySpan<byte>(rows, (int)length), LoginFileJson.Default.Int32Array);
            if (choices is null || choices.Length > CredentialFile.MaximumRows) return CoreStatus.InvalidMessage;
            var summary = window.Management.CommitImport(LoginGuid(review), choices);
            if (summary is null) return CoreStatus.Empty;
            *result = Allocate(JsonSerializer.SerializeToUtf8Bytes(summary, LoginFileJson.Default.LoginImportResult));
            return CoreStatus.Ok;
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_login_import_cancel_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static void HostLoginImportCancel(ulong handle) {
        if (LoginWindows.TryGetValue(handle, out var entry)) entry.Window.Management.CancelImport();
    }

    #endregion
}

[JsonSourceGenerationOptions(PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase)]
[JsonSerializable(typeof(LoginFileSpace))]
[JsonSerializable(typeof(LoginImportPreview))]
[JsonSerializable(typeof(LoginImportResult))]
[JsonSerializable(typeof(int[]))]
internal sealed partial class LoginFileJson : JsonSerializerContext;
