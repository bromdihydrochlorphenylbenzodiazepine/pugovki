"""Launch only our own EXE using a reduced copy of the current token."""
import ctypes as c
from ctypes import wintypes as w
import time
from smoke import user, exe, window_class
from lifecycle import registered

adv = c.WinDLL("advapi32", use_last_error=True)
kernel = c.WinDLL("kernel32", use_last_error=True)


def check(result):
    if not result:
        raise c.WinError(c.get_last_error())


class Startup(c.Structure):
    _fields_ = [("cb", w.DWORD), ("padding", c.c_byte*100)]


class Process(c.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


def elevated(token):
    val, size = w.DWORD(), w.DWORD()
    check(adv.GetTokenInformation(token, 20, c.byref(val), 4, c.byref(size)))
    return val.value


def integrity(token):
    size = w.DWORD()
    data = c.create_string_buffer(128)
    check(adv.GetTokenInformation(token, 25, data, len(data), c.byref(size)))
    sid = c.c_void_p.from_buffer(data)
    # Mandatory label SID S-1-16-RID, one subauthority.
    return c.c_uint32.from_address(sid.value + 8).value


source, limited, child = w.HANDLE(), w.HANDLE(), w.HANDLE()
startup, proc = Startup(), Process()
startup.cb = c.sizeof(startup)
hwnd = None
try:
    # The disposable copy inherits the handle access mask.
    check(adv.OpenProcessToken(w.HANDLE(-1), 0x008b, c.byref(source)))
    check(adv.CreateRestrictedToken(source, 5, 0, None, 0, None, 0, None, c.byref(limited)))
    if integrity(limited) > 8192:
        # LUA_TOKEN can retain the original integrity label when UAC
        # is disabled. Lower only the disposable restricted token.
        medium = c.c_void_p()
        check(adv.ConvertStringSidToSidW("S-1-16-8192", c.byref(medium)))
        try:
            label = (c.c_size_t*2)(medium.value, 0x20)
            check(adv.SetTokenInformation(limited, 25, c.byref(label),
                                          c.sizeof(label) + adv.GetLengthSid(medium)))
        finally:
            kernel.LocalFree(medium)
    print("elevated", elevated(source), "->", elevated(limited), "integrity", integrity(limited))
    assert not elevated(limited) and integrity(limited) <= 8192
    check(adv.CreateProcessAsUserW(limited, str(exe), None, None, None, False, 0, None, None,
                                   c.byref(startup), c.byref(proc)))
    check(adv.OpenProcessToken(w.HANDLE(proc.process), 8, c.byref(child)))
    assert not elevated(child) and integrity(child) <= 8192
    for _ in range(60):
        time.sleep(.1)
        candidate = user.FindWindowW(window_class, None)
        pid = w.DWORD()
        user.GetWindowThreadProcessId(candidate, c.byref(pid))
        if pid.value == proc.pid:
            hwnd = candidate
            if len(registered(hwnd)) == 4:
                break
    assert hwnd and registered(hwnd) == [1, 2, 3, 4]
    print("non-elevated tray startup passed")
finally:
    if hwnd:
        user.PostMessageW(hwnd, 0x10, 0, 0)
    if proc.process and kernel.WaitForSingleObject(w.HANDLE(proc.process), 4000) == 258:
        kernel.TerminateProcess(w.HANDLE(proc.process), 1)
    for handle in (child.value, proc.thread, proc.process, limited.value, source.value):
        if handle:
            kernel.CloseHandle(w.HANDLE(handle))
