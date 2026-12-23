"""Launch a private test instance and address only its own hidden HWND."""
import ctypes as c
import os
import subprocess
import time
from pathlib import Path

user = c.WinDLL("user32")
user.FindWindowW.restype = c.c_void_p
user.PostMessageW.argtypes = [c.c_void_p, c.c_uint, c.c_size_t, c.c_ssize_t]
user.GetWindowThreadProcessId.argtypes = [c.c_void_p, c.POINTER(c.c_ulong)]
exe = Path(__file__).resolve().parents[1] / "release/pugovki.exe"


window_class = "pugovki.Tray"
if os.getenv("PUGOVKI_PRIVATE_TEST"):
    exe = Path(os.environ["PUGOVKI_PRIVATE_TEST"]).resolve()
    window_class = "pugovki.PrivateTest"


def launch(path):
    p = subprocess.Popen([path])
    for _ in range(100):
        if p.poll() is not None:
            raise RuntimeError(f"startup failed or already running ({p.returncode:#x})")
        hwnd = user.FindWindowW(window_class, None)
        pid = c.c_ulong()
        if hwnd:
            user.GetWindowThreadProcessId(hwnd, c.byref(pid))
            if pid.value == p.pid:
                return p, hwnd
        time.sleep(.05)
    p.kill()
    raise TimeoutError("window")


def stop(p, hwnd):
    assert user.PostMessageW(hwnd, 0x10, 0, 0)
    assert p.wait(8) == 0


if __name__ == "__main__":
    print("Administrator token:", bool(c.windll.shell32.IsUserAnAdmin()))
    proc, handle = launch(exe)
    try:
        assert subprocess.run([exe], timeout=4).returncode == 0
        time.sleep(2)
        assert proc.poll() is None
    finally:
        stop(proc, handle)
    print("startup / second instance / WM_CLOSE passed")
