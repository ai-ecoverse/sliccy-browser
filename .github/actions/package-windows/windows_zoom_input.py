"""Send a window-scoped zoom input to the installed Windows smoke test."""
import ctypes
import sys
from ctypes import wintypes

# These are the native virtual keys Chromium receives, including the distinct keypad keys.
KEYS = {"equal": 0xBB, "plus": 0xBB, "minus": 0xBD, "reset": 0x30,
        "keypad-plus": 0x6B, "keypad-minus": 0x6D, "keypad-reset": 0x60}
user = ctypes.WinDLL("user32", use_last_error=True)


def bind(name, result, *args):
    function = getattr(user, name)
    function.argtypes = args
    function.restype = result
    return function


def private_window(pid):
    find = bind("FindWindowExW", wintypes.HWND, wintypes.HWND, wintypes.HWND,
                wintypes.LPCWSTR, wintypes.LPCWSTR)
    owner = bind("GetWindowThreadProcessId", wintypes.DWORD, wintypes.HWND, ctypes.POINTER(wintypes.DWORD))
    window = None
    while window := find(None, window, "Chrome_WidgetWin_1", "Private Browsing"):
        process = wintypes.DWORD()
        thread = owner(window, ctypes.byref(process))
        if process.value == pid:
            return window, thread
    raise RuntimeError(f"No Private Window belongs to smoke process {pid}")


def deliver(window, message, wparam, lparam):
    send = bind("SendMessageTimeoutW", wintypes.LPARAM, wintypes.HWND, wintypes.UINT, wintypes.WPARAM,
                wintypes.LPARAM, wintypes.UINT, wintypes.UINT, ctypes.POINTER(ctypes.c_size_t))
    if not send(window, message, wparam, lparam, 2, 2000, ctypes.byref(ctypes.c_size_t())):
        raise ctypes.WinError(ctypes.get_last_error())


def wheel(window, x, y):
    aware = bind("SetThreadDpiAwarenessContext", wintypes.HANDLE, wintypes.HANDLE)
    if not aware(-4):
        raise ctypes.WinError(ctypes.get_last_error())
    dpi = bind("GetDpiForWindow", wintypes.UINT, wintypes.HWND)(window)
    point = wintypes.POINT(round(x * dpi / 96), round(y * dpi / 96))
    to_screen = bind("ClientToScreen", wintypes.BOOL, wintypes.HWND, ctypes.POINTER(wintypes.POINT))
    if not dpi or not to_screen(window, ctypes.byref(point)):
        raise ctypes.WinError(ctypes.get_last_error())
    # WM_MOUSEWHEEL carries MK_CONTROL, one wheel notch, and screen coordinates.
    deliver(window, 0x020A, (120 << 16) | 0x0008, (point.x & 0xffff) | ((point.y & 0xffff) << 16))


def shortcut(window, thread, name):
    # Apply modifiers only to the test window's message queue for the synchronous
    # key messages. No global SendInput, cursor movement, or foreground switch.
    peek = bind("PeekMessageW", wintypes.BOOL, ctypes.POINTER(wintypes.MSG), wintypes.HWND,
                wintypes.UINT, wintypes.UINT, wintypes.UINT)
    peek(ctypes.byref(wintypes.MSG()), None, 0, 0, 0)
    caller = ctypes.windll.kernel32.GetCurrentThreadId()
    attach = bind("AttachThreadInput", wintypes.BOOL, wintypes.DWORD, wintypes.DWORD, wintypes.BOOL)
    if not attach(caller, thread, True):
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        state = (ctypes.c_ubyte * 256)()
        if not user.GetKeyboardState(state):
            raise ctypes.WinError(ctypes.get_last_error())
        original = type(state).from_buffer_copy(state)
        try:
            state[0x11] = state[0xA2] = 0x80  # Control and Left Control
            state[0x10] = state[0xA0] = 0x80 if name == "plus" else 0
            if not user.SetKeyboardState(state):
                raise ctypes.WinError(ctypes.get_last_error())
            key = KEYS[name]
            scan = user.MapVirtualKeyW(key, 0)
            deliver(window, 0x0100, key, (scan << 16) | 1)
            deliver(window, 0x0101, key, (scan << 16) | 0xC0000001)
        finally:
            user.SetKeyboardState(original)
    finally:
        attach(caller, thread, False)


if __name__ == "__main__":
    hwnd, owner_thread = private_window(int(sys.argv[1]))
    action = sys.argv[2]
    if action == "wheel":
        wheel(hwnd, float(sys.argv[3]), float(sys.argv[4]))
    else:
        shortcut(hwnd, owner_thread, action)
