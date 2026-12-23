"""Build the production raster probe, validate DIBs and write lossless PNGs.
Run on Windows x64 with fasm and INCLUDE set. No Python packages needed.
"""
from pathlib import Path
import struct
import subprocess
import tempfile
import zlib
from lifecycle import snapshot

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'tests' / 'previews'
STYLES = 'classic pixel pixel_bold digital modern'.split()
SIZES = (16, 20, 24, 28, 32, 48, 64, 128)
USAGE = (0, 1, 7, 9, 11, 37, 54, 88, 99, 100)
TEMP = (7, 37, 54, 88, 100, 123, -1)
NAMES = 'cpu_temperature cpu_usage gpu_temperature gpu_usage'.split()


class Probe:
    def __init__(self, process, ini):
        self.process, self.ini = process, ini
        self.reload = False
        self.count = 0

    def config(self, data):
        self.ini.write_text(data, encoding='ascii')
        self.reload = True

    def draw(self, side, metric, value, light=0, color=None):
        proc = self.process
        proc.stdin.write(struct.pack('<4i', -side if self.reload else side, metric, value, light))
        proc.stdin.flush()
        self.reload = False
        raw = proc.stdout.read(side * side * 4)
        assert len(raw) == side * side * 4, proc.poll()
        pixels = memoryview(raw).cast('I')
        if color is None:
            color = ((0x67e8f9, 0x60a5fa), (0x087e99, 0x2458ad))[light][metric // 2]
        if value < 0:
            color = 0x808080
        assert set(pixels) == {0, 0xff000000 | color}, (side, metric, value, light)
        assert not any(pixels[:side]) and not any(pixels[-side:]) and not any(pixels[::side])
        self.count += 1
        return raw


def check_config(p):
    reference = []
    for style in STYLES:
        p.config('[display]\nglyph=' + style)
        reference.append(tuple(p.draw(16, m, 37)[3::4] for m in (0, 1)))
    assert len(set(reference)) == 5
    cfg = '[display]\nglyph=modern\n'
    for name, style in zip(NAMES, STYLES):
        cfg += f'{name}_glyph={style}\n'
    cfg += '[colors]\nthermal_colors=1\n'
    colors = [0, 0xffffff, 0x111222, 0xabcdef, 1, 0x123456, 0xff00ff, 0x55aa55]
    for i, color in enumerate(colors):
        cfg += NAMES[i % 4] + ('_light' if i >= 4 else '') + f'=#{color:06x}\n'
    p.config(cfg)
    for light in (0, 1, 0):
        for i in range(4):
            color = colors[light * 4 + i]
            assert p.draw(16, i, 37, light, color)[3::4] == reference[i][i%2]
            p.draw(16, i, -2, light)
            p.draw(16, i, 80, light, color if i % 2 else 0xfbbf24)
            p.draw(16, i, 95, light, color if i % 2 else 0xf87171)
    p.config('[display]\nglyph=modern\ncpu_temperature_glyph=inherit\ncpu_usage_glyph=bad\n'
             '[colors]\ncpu_usage_light=inherit\ncpu_temperature=#abcd\n')
    for i in range(4):
        assert p.draw(16, i, 37, 1)[3::4] == reference[4][i%2]
    p.config('[display]\nshow_units=0')
    hidden = p.draw(16, 0, 37)
    assert hidden == p.draw(16, 1, 37)
    assert p.draw(16, 0, 100) == p.draw(16, 1, 100)
    p.config('[display]\nunit_position=inline')
    assert hidden == p.draw(16, 0, 37)
    assert p.draw(32, 0, 100) != p.draw(32, 1, 100)
    for n in range(16, 129):
        for v in (1, 37, 100):
            assert (p.draw(n, 0, v) != p.draw(n, 1, v)) == (n >= 8 * (len(str(v)) + 1))
    p.config('[display]\nunit_position=invalid\nglyph=invalid')
    assert p.draw(16, 0, 37)[3::4] == reference[0][0]


def check_layout(p):
    for style in STYLES:
        p.config('[display]\nglyph=' + style)
        for n in range(16, 129):
            margin, width = n // 16, max(5, n // 4)
            x = n - width - (margin if n >= 18 else 0)
            units = {}
            cases = range(151) if n in (16, 20, 24, 28, 32) else (7, 37, 100)
            seen = set()
            for v in cases:
                frames = []
                for metric in (0, 1):
                    a = bytearray(p.draw(n, metric, v)[3::4])
                    area = []
                    for y in range(margin, margin + width):
                        k = y * n + x
                        assert not a[k-1]
                        area.append(bytes(a[k:k+width]))
                        a[k:k+width] = bytes(width)
                    assert area == units.setdefault(metric, area)
                    if v < 100:
                        assert all(not any(a[i:i+n-x+1]) for i in range(x-1, n*n, n))
                    else:
                        assert not any(a[:n*(2*margin+width)])
                    frames.append(bytes(a))
                assert frames[0] == frames[1] and any(frames[0])
                assert frames[0] not in seen, (style, n, v)
                seen.add(frames[0])
            assert units[0] != units[1] and all(any(map(any, rows)) for rows in units.values())


# Tiny chart captions only. All samples below are actual DIB pixels.
LABELS = dict(zip('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-',
    '25755 65656 34443 65556 74647 74644 34553 55755 72227 11152 '
    '55655 44447 57755 57555 25552 65644 25573 65655 34216 72222 '
    '55557 55552 55775 55255 55222 71247 75557 26227 71247 71317 '
    '55711 74617 74757 71122 75757 75717 00700'.split()))


# Lowercase caption letters, with two extra rows for descenders.
LABELS.update(zip('pugovki', '0065644 0055700 0035316 0025200 0055200 4456500 2022200'.split()))


def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data))


def chart(n, scale, rows):
    cell = n * scale + 14
    w = 132 + 10 * cell
    h = 2 * (42 + len(rows) * cell + 10)
    lines = []

    def label(x, y, text, color):
        for ch in text:
            for row, digit in enumerate(LABELS.get(ch, '')):
                for col in range(3):
                    if int(digit) & (4 >> col):
                        j = 3 * (x + 2 * col)
                        for dy in (0, 1):
                            lines[y+2+2*row+dy][j:j+6] = color*2
            x += 8

    for light in (0, 1):
        bg = bytes.fromhex(('161c25', 'f4f6fa')[light])
        fg = bytes.fromhex(('bbccdf', '334863')[light])
        y = len(lines)
        lines.extend(bytearray(bg*w) for _ in range(h//2))
        label(18, y+14, f'pugovki   {n} PX   {scale}X   ' + ('LIGHT' if light else 'DARK'), fg)
        y += 42
        for title, frames in rows:
            label(18, y+(cell-14)//2, title.upper().replace('_', ' '), fg)
            for col, raw in enumerate(frames[light]):
                x = 3 * (128 + col*cell)
                for r in range(n):
                    row = raw[r*n*4:(r+1)*n*4]
                    rgb = b''.join((row[k:k+3][::-1] if row[k+3] else bg)*scale
                                   for k in range(0, len(row), 4))
                    for dy in range(scale):
                        lines[y+7+r*scale+dy][x:x+len(rgb)] = rgb
            y += cell
    header = struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)
    data = zlib.compress(b''.join(b'\0'+line for line in lines))
    (OUT / f'{n}-{scale}x.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR', header)
                                          +chunk(b'IDAT', data)+chunk(b'IEND', b''))


def previews(p):
    OUT.mkdir(exist_ok=True)
    for n in SIZES:
        rows = []
        for metric, cases, show in [(0, range(10), 0), (1, USAGE, 1), (2, TEMP, 1)]:
            for style in STYLES:
                p.config(f'[display]\nglyph={style}\nshow_units={show}')
                rows.append((style, [[p.draw(n, metric, v, theme) for v in cases] for theme in (0, 1)]))
        chart(n, 1, rows)
        chart(n, max(2, 80//n), rows)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as temp:
        exe = Path(temp) / 'preview.exe'
        subprocess.run(['fasm', '-d', 'TEST=1', '-d', 'PREVIEW=1', 'src/main.asm', exe],
                       cwd=ROOT, check=True)
        with subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as process:
            probe = Probe(process, exe.with_name('pugovki.ini'))
            check_config(probe)
            before = snapshot(process)
            check_layout(probe)
            previews(probe)
            after = snapshot(process)
            print(probe.count, 'frames. Handles/GDI/USER/private KiB', before[2:], after[2:])
            assert before[3:5] == after[3:5]
            process.stdin.close()
            assert process.wait(5) == 0
