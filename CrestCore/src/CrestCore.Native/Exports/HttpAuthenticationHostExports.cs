using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;

using CrestCore.Application;
using CrestCore.Contracts;

namespace CrestCore.Native;

public static unsafe partial class Exports {
    #region Actions - Native HTTP authentication

    [UnmanagedCallersOnly(EntryPoint = "crest_host_http_auth_begin_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostHttpAuthBegin(ulong handle, byte* context, nuint length, CrestBuffer* savingSpace, nint target,
        delegate* unmanaged[Cdecl]<nint, byte*, nuint, byte*, nuint, int> receive) {
        if (context == null || length is 0 or > 8192 || savingSpace == null || receive == null)
            return CoreStatus.InvalidArgument;
        *savingSpace = default;
        return OnLoginWindow(handle, window => {
            var reader = new WireReader(new ReadOnlySpan<byte>(context, (int)length).ToArray());
            var page = reader.ReadGuid();
            var origin = new CredentialOrigin(reader.ReadString(), reader.ReadString(), reader.ReadInt32());
            var space = new HttpAuthenticationScope((AuthenticationScheme)reader.ReadInt32(), reader.ReadString());
            bool retry = reader.ReadBool();
            reader.EnsureEnd();
            var destination = window.HttpAuthentication.Begin(new(page, origin, space), retry, (username, password) => {
                byte[] user = Encoding.UTF8.GetBytes(username);
                fixed (byte* u = user)
                fixed (byte* p = password)
                    return receive(target, u, (nuint)user.Length, p, (nuint)password.Length) == CoreStatus.Ok
                        ? LoginVaultStatus.Success : LoginVaultStatus.Cancelled;
            });
            if (destination is not null) *savingSpace = Allocate(Encoding.UTF8.GetBytes(destination));
            return CoreStatus.Ok;
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_http_auth_submit_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostHttpAuthSubmit(ulong handle, byte* page, byte* user, nuint userLength, byte* password, nuint passwordLength) {
        if (page == null || userLength > 4096 || user == null && userLength != 0
            || password == null || passwordLength is 0 or > LoginVaultCipher.MaximumPasswordBytes) return CoreStatus.InvalidArgument;
        return OnLoginWindow(handle, window => {
            window.HttpAuthentication.Submit(LoginGuid(page),
                Encoding.UTF8.GetString(new ReadOnlySpan<byte>(user, (int)userLength)),
                new ReadOnlySpan<byte>(password, (int)passwordLength), save: true);
            return CoreStatus.Ok;
        });
    }

    [UnmanagedCallersOnly(EntryPoint = "crest_host_http_auth_finish_v1", CallConvs = [typeof(CallConvCdecl)])]
    public static int HostHttpAuthFinish(ulong handle, byte* page, int succeeded) {
        if (page == null) return CoreStatus.InvalidArgument;
        return OnLoginWindow(handle, window => {
            window.HttpAuthentication.Finish(LoginGuid(page), succeeded != 0);
            return CoreStatus.Ok;
        });
    }

    #endregion
}
