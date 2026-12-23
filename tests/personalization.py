"""Headless HMENU, persistence and raster tests. Shell acknowledgement and menu selection are simulated."""
import contextlib
import stat
import struct
import subprocess
import tempfile
import time
from pathlib import Path
from lifecycle import snapshot
from preview import Probe, ROOT, STYLES, check_config, check_layout

CHOICES = [STYLES, 'ice_blue sapphire ocean neon monochrome amber custom'.split(),
           'always auto never'.split()]
KEYS = ['glyph_style', 'preset', 'units_mode']
PALETTES = [
    (0x67e8f9, 0x60a5fa, 0x07677e, 0x2458ad),
    (0x818cf8, 0x38bdf8, 0x4338ca, 0x075985),
    (0x2dd4bf, 0x38bdf8, 0x0f766e, 0x0369a1),
    (0x4ade80, 0x22d3ee, 0x15803d, 0x0e7490),
    (0xe5e7eb, 0xa1a1aa, 0x1f2937, 0x52525b),
    (0xfde68a, 0xfb923c, 0x854d0e, 0x9a3412),
]


@contextlib.contextmanager
def probe_process(directory, mode):
    exe = directory / (mode + '.exe')
    subprocess.run(['fasm', '-d', 'TEST=1', '-d', mode+'=1', 'src/main.asm', exe],
                   cwd=ROOT, check=True)
    with subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        try:
            yield p
        finally:
            p.stdin.close()
            assert p.wait(8) == 0, hex(p.returncode)


def menu(p, state, command, icon=1, legacy=0, inherited=0):
    p.stdin.write(struct.pack('<2i', command, icon))
    p.stdin.flush()
    flags, glyph, color, units, *shown, epoch, interval, present = struct.unpack('<11i', p.stdout.read(44))
    active = state[0] if state[0] != 5 else inherited
    expected = 1 << active | 1 << (6+state[1]) | 1 << (13+max(legacy, state[2]))
    mask, ms = state[3:] or (15, 1000)
    expected |= mask << 16
    assert flags == expected, (flags, expected, state)
    if 64 <= command < 68:
        state[3] = (mask ^ (1 << (command-64))) or mask
    elif 16 <= command < 64 and command != 21:
        state[command//16-1] = command % 16
    if len(state) == 3:
        assert shown == [37, 0, 99, 100] and epoch == 0, (shown, epoch)
    if command == 1:
        state[0] = 5
    assert [glyph, color, units] == state[:3]
    mask, ms = state[3:] or (15, 1000)
    if command != 1:
        assert interval == ms
    assert present == sum((mask >> i & 1) << (8*i) for i in range(4))
    return epoch


def wait_tick(p, ms):
    start = time.monotonic()
    p.stdin.write(struct.pack('<2i', -1, 0))
    p.stdin.flush()
    assert len(p.stdout.read(44)) == 44
    elapsed = (time.monotonic() - start) * 1000
    print(f'WM_TIMER {ms} ms, observed {elapsed:.0f} ms')
    assert ms - 120 < elapsed < ms + 500


def test_controls(d):
    ini = d/'pugovki.ini'
    ini.write_bytes(b'[General]\nupdate_interval_ms = 725 ; keep\n[display]\n'
                    b'color_preset=Arctic\nglyph=pixel\ncpu_usage_glyph=pixel\n'
                    b'[colors]\ncpu_usage=#AB12CD\n')
    state = [5, 1, -1, 15, 725]
    with probe_process(d, 'MENUTEST') as p:
        for cmd in (85, 21, 64, 65, 66, 67, 65, 67):
            epoch = menu(p, state, cmd, inherited=1)
            assert epoch == int(cmd not in (85, 21))
        assert state[3] == 2
        assert ini.read_text().count('update_interval_ms = 725 ; keep') == 1
        assert ini.read_text().endswith('[colors]\ncpu_usage=#AB12CD\n')
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 0, inherited=1)
        wait_tick(p, 725)
        ini.write_text(ini.read_text().replace('725 ; keep', '375 ; keep'))
        menu(p, state, 1, inherited=1)
        state[4] = 375
        wait_tick(p, 375)
        before = snapshot(p)
        for i in range(400):
            menu(p, state, 64 + (0, 2, 3)[i % 3], inherited=1)
        after = snapshot(p)
        print('400 visibility toggles, handles/GDI/USER', before[2:5], after[2:5])
        assert before[2:5] == after[2:5]
    ini.write_bytes(b'[display]\ncpu_temperature=0\ncpu_usage=0\ngpu_temperature=0\ngpu_usage=0\n')
    state = [5, 6, -1, 15, 1000]
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 65)
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 0)
    ini.unlink()
    with probe_process(d, 'MENUTEST') as p:
        menu(p, [5, 6, -1, 15, 1000], 35)
        assert ini.read_bytes() == b'[colors]\r\npreset=neon\r\n'


def test_menu(d):
    ini, tmp = d/'pugovki.ini', d/'pugovki.tmp'
    state = [5, 6, -1]
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 17)
        assert ini.read_bytes() == b'[display]\r\nglyph_style=pixel\r\n'
        template = (b'\xef\xbb\xbf; UTF-8 \xd0\xaf\n[DISPLAY]\nCPU_USAGE_GLYPH=modern\n'
                    b'  Glyph_Style\t=  %s \t; keep\nunknown=123\n%s'
                    b'[colors]\ncpu=#010203\ncpu_usage_light=#123456\n%s[other]\nunits_mode=no')
        ini.write_bytes(template % (b'pixel', b'', b''))
        for group, choices in enumerate(CHOICES):
            for i, choice in enumerate(choices):
                menu(p, state, 16*(group+1)+i, 1+i%4)
                tokens = [(KEYS[k]+'='+CHOICES[k][state[k]]+'\n').encode()
                          if k <= group else b'' for k in (2, 1)]
                assert ini.read_bytes() == template % (CHOICES[0][state[0]].encode(), *tokens)
                assert not tmp.exists()
        menu(p, state, 19)
        menu(p, state, 35)
        menu(p, state, 49)
        menu(p, state, 1)
        menu(p, state, 0, inherited=5)
    with probe_process(d, 'MENUTEST') as p:
        state = [3, 3, 1]
        menu(p, state, 0)
        menu(p, state, 18)
        original = ini.read_bytes()
        ini.chmod(stat.S_IREAD)
        try:
            menu(p, state, 32)
            assert ini.read_bytes() == original and not tmp.exists()
        finally:
            ini.chmod(stat.S_IWRITE)
        tmp.write_bytes(b'foreign')
        menu(p, state, 20)
        assert tmp.read_bytes() == b'foreign' and ini.read_bytes() == original
        tmp.unlink()
        for bad in (b'a\0b', b'x'*65536, b'x'*65537):
            ini.write_bytes(bad)
            menu(p, state, 50)
            assert ini.read_bytes() == bad and not tmp.exists()
        ini.write_bytes(b'[display]\r\nunits_mode=auto\r\nUnits_Mode = never ; test')
        menu(p, state, 48)
        assert ini.read_bytes() == b'[display]\r\nunits_mode=always\r\n; test'
        before = snapshot(p)
        for i in range(400):
            menu(p, state, 0 if i%2 else 16+i//2%5, 1+i%4)
        after = snapshot(p)
        print('400 menus, handles/GDI/USER', before[2:5], after[2:5])
        assert before[2:5] == after[2:5]
    ini.unlink()


def test_migration(d):
    ini = d/'pugovki.ini'
    ini.write_bytes(b'[display]\r\nColor_Preset = Arctic ; keep me\r\n# user')
    state = [5, 1, -1]
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 35)
        menu(p, state, 35)
        assert ini.read_bytes() == b'[display]\r\n; keep me\r\n# user\r\n[colors]\r\npreset=neon\r\n'
    ini.write_bytes(b'[COLORS]\nPreset = neon ; palette\ncpu_usage=#ab12CD\n'
                    b'preset=amber\n[display]\ncolor_preset=ocean\n')
    state[1] = 5
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 38)
        menu(p, state, 38)
        assert ini.read_bytes() == b'[COLORS]\nPreset = custom ; palette\ncpu_usage=#ab12CD\n[display]\n'
    with probe_process(d, 'MENUTEST') as p:
        menu(p, state, 0)


def test_raster(d):
    with probe_process(d, 'PREVIEW') as p:
        probe = Probe(p, d/'pugovki.ini')
        check_config(probe)
        before = snapshot(p)
        check_layout(probe)
        for style in STYLES:
            probe.config('[display]\nglyph='+style)
            reference = probe.draw(16, 1, 37)
            for mode in CHOICES[2]:
                probe.config(f'[display]\nunits_mode={mode}\nshow_units=0\nunit_position=inline\n'
                             f'cpu_usage_glyph=modern\nglyph_style={style}')
                if mode == 'always':
                    assert probe.draw(16, 1, 37) == reference
                for n in (16, 20, 24, 32):
                    for v in (0, 1, 7, 9, 10, 37, 99, 100, 123, -1):
                        for m in (0, 2):
                            visible = v >= 0 and (mode == 'always' or mode == 'auto' and v < 10)
                            assert (probe.draw(n, m, v) != probe.draw(n, m+1, v)) == visible
        for name, palette in zip(CHOICES[1], PALETTES):
            probe.config(f'[colors]\npreset={name}\nthermal_colors=1\n'
                         'cpu_usage=#111111\ngpu_temperature_light=#222222')
            for light in (0, 1, 0):
                for m in range(4):
                    probe.draw(20, m, 37, light, palette[light*2+m//2])
                    probe.draw(20, m, -1, light)
                    if m%2 == 0:
                        probe.draw(20, m, 80, light, 0xfbbf24)
                        probe.draw(20, m, 99, light, 0xf87171)
        probe.config('[display]\nglyph_style=custom\ncpu_usage_glyph=modern\ncolor_preset=custom\n'
                     '[colors]\ncpu_usage=#111111\ngpu_light=#222222')
        assert probe.draw(16, 1, 37, 0, 0x111111)[3::4] == reference[3::4]
        probe.draw(20, 2, 37, 1, 0x222222)
        after = snapshot(p)
        print(probe.count, 'DIBs, handles/GDI/USER', before[2:5], after[2:5])
        assert before[3:5] == after[3:5]


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='pugovki ') as temp:
        test_menu(Path(temp))
        test_controls(Path(temp))
        test_migration(Path(temp))
        test_raster(Path(temp))
