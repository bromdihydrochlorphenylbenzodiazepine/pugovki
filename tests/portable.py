"""Exercise read-only launch and Shell menu reload on a private copy."""
import ctypes as c
from ctypes import wintypes as w
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from lifecycle import registered
from smoke import exe, launch, stop, user

user.FindWindowExW.argtypes = [w.HWND, w.HWND, w.LPCWSTR, w.LPCWSTR]
user.FindWindowExW.restype = w.HWND


def invoke_item(menu, child):
    # MSAA IAccessible::accDoDefaultAction(VARIANT child).
    import uuid
    accessible = c.c_void_p()
    iid = uuid.UUID("618736e0-3c3d-11cf-810c-00aa00389b71").bytes_le
    hr = c.windll.oleacc.AccessibleObjectFromWindow(w.HWND(menu), -4, iid, c.byref(accessible))
    assert hr == 0, hex(hr)
    vtbl = c.cast(accessible, c.POINTER(c.POINTER(c.c_void_p))).contents
    try:
        variant = (c.c_uint64 * 3)(3, child, 0)  # VT_I4
        invoke = c.WINFUNCTYPE(c.c_long, c.c_void_p, c.c_void_p)(vtbl[25])
        hr = invoke(accessible, c.byref(variant))
        assert hr == 0, hex(hr)
    finally:
        c.WINFUNCTYPE(c.c_ulong, c.c_void_p)(vtbl[2])(accessible)


def menu_action(hwnd, pid, last):
    assert user.PostMessageW(hwnd, 0x8001, 2, 0x205)
    for _ in range(40):
        time.sleep(.05)
        menu = None
        while True:
            menu = user.FindWindowExW(None, menu, "#32768", None)
            if not menu:
                break
            owner = w.DWORD()
            user.GetWindowThreadProcessId(menu, c.byref(owner))
            if owner.value == pid:
                invoke_item(menu, 8 if last else 6)
                return
    raise RuntimeError("menu not found")


with tempfile.TemporaryDirectory(prefix="Пуговки read only ") as temp:
    path = Path(temp)
    app = path / "pugovki.exe"
    ini = path / "pugovki.ini"
    shutil.copy(exe, app)
    ini.write_bytes(b"[display]\ncpu_temperature=0\n")
    # Deny creating files and subdirectories here only. No inheritance.
    subprocess.run(["icacls", path, "/deny", "*S-1-1-0:(WD,AD)"], check=True)
    try:
        try:
            (path / "write-check").touch()
        except PermissionError:
            print("directory write denied")
        else:
            raise AssertionError("directory writable")
        p, hwnd = launch(app)
        try:
            time.sleep(2)
            assert registered(hwnd) == [2, 3, 4]
            print("read-only startup passed")
        finally:
            stop(p, hwnd)
    finally:
        subprocess.run(["icacls", path, "/remove:d", "*S-1-1-0"], check=True)
    p, hwnd = launch(app)
    try:
        time.sleep(1.5)
        assert registered(hwnd) == [2, 3, 4]
        ini.write_bytes(b"[display]\ngpu_temperature=0\ngpu_usage=0\nglyph=modern\ncpu_usage_glyph=pixel_bold\n[colors]\ncpu_usage=#abcdef\n")
        menu_action(hwnd, p.pid, False)
        time.sleep(1)
        print("after Reload config", registered(hwnd))
        assert registered(hwnd) == [1, 2]
        menu_action(hwnd, p.pid, True)
        assert p.wait(4) == 0
        assert not registered(hwnd)
        print("Exit passed")
    finally:
        if p.poll() is None:
            user.PostMessageW(hwnd, 0x1f, 0, 0)
            stop(p, hwnd)
