"""Run with Python 3 on Windows x64, after building both PE files."""
import sys
import struct
import subprocess
import tempfile
import shutil
from pathlib import Path

here = Path(__file__).resolve().parent
root = here.parent
default = (-1, 1000, 1, 1, 1, 1, 1, 0x67E8F9, 0x60A5FA, 0x087E99, 0x2458AD,
           0xFBBF24, 0xF87171, 0x808080, 0, 80, 95, 80, 90, 0, 6, 0, 0) + (-1,) * 12 + (5, 6, -1)


def run(directory, data, changes):
    if data is not None:
        (directory / "pugovki.ini").write_bytes(data)
    result = subprocess.run([directory / "check.exe"], cwd=root, capture_output=True, timeout=15)
    assert result.returncode == 0, hex(result.returncode)
    out = result.stdout
    expect = list(default)
    for i, value in changes.items():
        expect[i] = value
    actual = struct.unpack_from("<38i", out)
    assert tuple(expect) == actual, (actual, expect)
    pos = 4 * len(default)
    for side in range(16, 33, 4):
        frames = set()
        for value in [-1, 0, 7, 82, 100, 123]:
            pixels = struct.unpack_from(f"<{side*side}I", out, pos)
            pos += 4 * len(pixels)
            ink = expect[13 if value < 0 else 8]
            override = expect[30 if value in (0, 100) else 29]
            if value >= 0 and expect[36] < 6:
                ink = (0x60A5FA, 0x38BDF8, 0x38BDF8, 0x22D3EE, 0xA1A1AA, 0xFB923C)[expect[36]]
            elif value >= 0 and override >= 0:
                ink = override
            if expect[14] and value not in (0, 100) and value >= expect[17]:
                ink = expect[12 if value >= expect[18] else 11]
            assert set(pixels) == {0, 0xff000000 | ink}
            assert not any(pixels[:side] + pixels[-side:])
            frames.add(pixels)
        assert len(frames) == 6
    assert len(out) == pos + 24, len(out)
    values = struct.unpack_from("<4iQ", out, pos)
    print("sample CPU degC, %, GPU degC, %, LUID", values)
    assert values[0] == -1
    assert all(-2 <= v <= 100 for v in values[1:4:2])
    if expect[0] == 65535:
        assert values[2:4] == (-1, -1) and values[4] == 0


def verify_pe():
    data = (Path(sys.argv[1]) if len(sys.argv)>1 else root / "release/pugovki.exe").read_bytes()
    u16 = lambda i: struct.unpack_from("<H", data, i)[0]
    u32 = lambda i: struct.unpack_from("<I", data, i)[0]
    pe = u32(60)
    opt = pe + 24
    assert data[pe:pe+4] == b"PE\0\0" and u16(pe+4) == 0x8664
    assert u16(opt) == 0x20b and u16(opt+68) == 2
    assert u16(opt+70) & 0x140 == 0x140 and not u32(opt+112+14*8) and u32(opt+112+5*8)
    sections = []
    for i in range(u16(pe+6)):
        h = opt + u16(pe+20) + i*40
        assert (u32(h+36) & 0xa0000000) != 0xa0000000
        sections.append((u32(h+12), u32(h+16), u32(h+20)))

    def offset(rva):
        return next(raw+rva-start for start, size, raw in sections if start <= rva < start+size)

    def name(rva):
        return data[offset(rva):].split(b"\0", 1)[0].decode("ascii")

    pos = offset(u32(opt+120))
    imports = {}
    while u32(pos+12):
        dll = name(u32(pos+12))
        thunk = offset(u32(pos))
        calls = []
        while u32(thunk):
            calls.append(name(u32(thunk)+2))
            thunk += 8
        imports[dll] = calls
        print(dll, ", ".join(calls))
        pos += 20
    assert set(imports) == {d+".dll" for d in
                            "kernel32 user32 shell32 gdi32 advapi32 dxgi cfgmgr32 pdh ole32 oleaut32".split()}
    assert "GetSystemFirmwareTable" in imports["kernel32.dll"]
    assert {"WriteFile", "FlushFileBuffers", "MoveFileExW", "DeleteFileW"} <= set(imports["kernel32.dll"])
    assert not {"CreateProcessW", "CreateProcessA", "WinExec"} & set(imports["kernel32.dll"])
    assert "GetMenuState" not in imports["user32.dll"]
    assert set(imports["ole32.dll"]) == {"CoInitializeEx", "CoUninitialize", "CoCreateInstance", "CoSetProxyBlanket"}
    assert set(imports["oleaut32.dll"]) == {"SysAllocString", "SysFreeString", "VariantClear"}
    assert imports["advapi32.dll"] == ["RegGetValueW"]
    table, length = struct.unpack_from("<II", data, opt+112+3*8)
    pos = offset(table)
    end = 0
    assert length == 43 * 12
    for start, stop, unwind in struct.iter_unpack("<III", data[pos:pos+length]):
        assert end <= start < stop
        assert data[offset(start):offset(start)+4] == bytes.fromhex("4883ec68")
        assert data[offset(stop-1)-4:offset(stop-1)+1] == bytes.fromhex("4883c468c3")
        assert data[offset(unwind):offset(unwind)+6] == bytes.fromhex("0104010004c2")
        end = stop
    print(len(data), "bytes,", length//12, "unwind entries, DLL flags", hex(u16(opt+70)))


if __name__ == "__main__":
    verify_pe()
    with tempfile.TemporaryDirectory(prefix="Пуговки pugovki ") as temp:
        path = Path(temp)
        shutil.copy(here / "check.exe", path)
        run(path, None, {})
        run(path, (root / "pugovki.ini").read_bytes(), {19: 2, 35: 1, 36: 4, 37: 1})
        run(path, b"[general]\nupdate_interval_ms=-1\n[gpu]\nadapter=65536\n", {})
        run(path, b"[gpu]\nadapter=-2\n[temperature]\nsource=gigabyte\nsensor=-1", {})
        run(path, b"[display]\nglyph_style=Digital\ncolor_preset=Ice_Blue\n"
                  b"units_mode=AUTO\nshow_units=0\nunits_mode=invalid", {6: 0, 35: 3, 36: 0, 37: 1})
        run(path, b"[colors]\nPRESET=Amber\n[display]\ncolor_preset=neon", {36: 5})
        run(path, b"[display]\ncolor_preset=neon\n[colors]\npreset=Arctic", {36: 1})
        run(path, b"[colors]\npreset=bad\n[display]\ncolor_preset=ocean", {36: 2})
        run(path, b"[display]\nglyph=PiXeL_BoLd\nunit_position=inline\ncpu_usage_glyph=modern\n"
                  b"gpu_usage_glyph=digital\ngpu_temperature_glyph=pixel\n[colors]\n"
                  b"gpu_temperature=#000000\ngpu_usage=#ffffff\ncpu_usage_light=#123456\n"
                  b"gpu_usage_light=#ffffff\ngpu_usage_light=inherit\nthermal_colors=1",
            {21: 1, 22: 2, 24: 4, 25: 1, 26: 3, 29: 0, 30: 0xffffff, 32: 0x123456, 14: 1})
        run(path, b"[display]\nglyph=foo\ncpu_usage_glyph=bad\nunit_position=left\n"
                  b"[colors]\ncpu_usage=#xyz123\ngpu_temperature_light=#123", {})
        run(path, b"[temperature]\nsource=gigabyte", {19: 1})
        run(path, b"[temperature]\nsource=Auto\nsensor=AUTO", {19: 2, 20: 6})
        run(path, b"[temperature]\nsource=auto\nsensor=6", {})
        run(path, b"[temperature]\nsource=gigabyte\nsensor=auto", {19: 1, 20: 6})
        run(path, b"[temperature]\nsource=GiGaByTe\nsensor=5", {19: 1, 20: 5})
        run(path, b"[temperature]\nsensor=0\nsource=gigabyte", {19: 1, 20: 0})
        run(path, b"[temperature]\nsource=gigabyte\nsensor=6", {})
        run(path, b"[temperature]\nsource=gigabyte\nsource=unknown", {})
        run(path, b"[temperature]\nsource=gigabyte\nsensor=2", {19: 1, 20: 2})
        run(path, b"\xef\xbb\xbf[general]\nUPDATE_interval_ms = 250 ;abc\r\n"
                  b"[display]\nCPU_USAGE = 0\n[colors]\ncpu=#aaBBcc\nthermal_colors=1\n"
                  b"[gpu]\nadapter=65535\n[temperature]\ncpu_critical=103",
            {1: 250, 3: 0, 7: 0xaabbcc, 14: 1, 0: 65535, 16: 103})
        run(path, b"[general]\nupdate_interval_ms=249\n[colors]\ncpu=#ffzz12\n"
                  b"gpu=#1234567\n[temperature]\ngpu_warning=92\n[display]\n"
                  b"cpu_temperature=0\ncpu_usage=0\ngpu_temperature=0\ngpu_usage=0\n"
                  b"[gpu]\nadapter=99999999999999999999\n[unknown]\ncpu_usage=0", {})
        run(path, b"[general]\nupdate_interval_ms=250\n\x00", {})
        run(path, b"[general]\nupdate_interval_ms=250\n" + b"x"*65536, {})
        run(path, b"[general]\nupdate_interval_ms=10000\n[display]\nshow_units=0", {1: 10000, 6: 0})
    print("PE, CPU/GPU arithmetic, config, raster and HICON checks passed")
