"""Interactive Windows desktop required. Only message the test process."""
import ctypes as c
from ctypes import wintypes as w
import os
import shutil
import sys
import tempfile
import time
from pathlib import Path
from smoke import exe, launch, stop, user

kernel = c.WinDLL("kernel32", use_last_error=True)
shell = c.WinDLL("shell32")
user.SendMessageTimeoutW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM, w.UINT, w.UINT, c.c_void_p]
psapi = c.WinDLL("psapi")
user.GetGuiResources.argtypes = [w.HANDLE, w.DWORD]
kernel.GetProcessHandleCount.argtypes = [w.HANDLE, c.POINTER(w.DWORD)]
kernel.GetProcessTimes.argtypes = [w.HANDLE] + [c.POINTER(c.c_ulonglong)] * 4
psapi.GetProcessMemoryInfo.argtypes = [w.HANDLE, c.c_void_p, w.DWORD]


class Identifier(c.Structure):
    _fields_ = [("size", w.DWORD), ("hwnd", w.HWND), ("id", w.UINT), ("guid", c.c_byte*16)]


class Memory(c.Structure):
    _fields_ = [("cb", w.DWORD), ("faults", w.DWORD), ("counters", c.c_size_t*9)]


def registered(hwnd):
    result = []
    for i in range(1, 5):
        identifier = Identifier(c.sizeof(Identifier), hwnd, i)
        rect = w.RECT()
        hr = shell.Shell_NotifyIconGetRect(c.byref(identifier), c.byref(rect))
        if hr >= 0:
            result.append(i)
    return result


def snapshot(p):
    h = int(p._handle)
    count = w.DWORD()
    assert kernel.GetProcessHandleCount(h, c.byref(count))
    memory = Memory()
    memory.cb = c.sizeof(memory)
    assert psapi.GetProcessMemoryInfo(h, c.byref(memory), memory.cb)
    times = [c.c_ulonglong() for _ in range(4)]
    assert kernel.GetProcessTimes(h, *(c.byref(x) for x in times))
    seconds = (times[2].value + times[3].value) / 1e7
    return (time.perf_counter(), seconds, count.value, user.GetGuiResources(h, 0),
            user.GetGuiResources(h, 1), memory.counters[8] // 1024)


def exercise(path, expected, seconds, *, check_shell=True):
    p, hwnd = launch(path)
    try:
        time.sleep(1.5)
        ids = registered(hwnd)
        print("Shell icon IDs", ids, flush=True)
        if check_shell:
            assert ids == expected
        taskbar = user.RegisterWindowMessageW("TaskbarCreated")
        assert taskbar
        for msg, param in [(0x1a, 0), (0x218, 4), (0x218, 18), (0x7e, 32),
                           (0x2e0, 0), (taskbar, 0)]:
            rect = w.RECT(0, 0, 100, 100)
            lp = c.addressof(rect) if msg == 0x2e0 else 0
            assert user.SendMessageTimeoutW(hwnd, msg, param, lp, 2, 4000, None), hex(msg)
            time.sleep(.15)
        time.sleep(1)
        if check_shell:
            assert registered(hwnd) == expected
        samples = [snapshot(p)]
        for _ in range(seconds):
            time.sleep(1)
            assert p.poll() is None
            samples.append(snapshot(p))
        a, b = samples[0], samples[-1]
        print("handles/GDI/USER/private KiB", a[2:], b[2:], "peak",
              [max(s[i] for s in samples) for i in range(2, 6)])
        elapsed = b[0]-a[0]
        print(f"{elapsed:.2f}s, CPU {b[1]-a[1]:.5f}s, {os.cpu_count()} logical processors, "
              f"system share {100*(b[1]-a[1])/elapsed/os.cpu_count():.4f}%")
    finally:
        stop(p, hwnd)
    assert not registered(hwnd)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="Пуговки pugovki ") as temp:
        path = Path(temp)
        app = path / "pugovki.exe"
        shutil.copy(exe, app)
        exercise(app, [1, 2, 3, 4], 1)
        assert list(path.iterdir()) == [app]
        ini = path / "pugovki.ini"
        ini.write_bytes(b"[display]\ncpu_temperature=0\x00\nbad")
        exercise(app, [1, 2, 3, 4], 1)
        ini.write_bytes(b"[display]\ncpu_temperature=0\ngpu_usage=0\n")
        exercise(app, [2, 3], 1)
    exercise(exe, [1, 2, 3, 4], int(sys.argv[1]) if len(sys.argv)>1 else 60)
