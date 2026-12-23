# pugovki

*little buttons for your hardware.*

A small hardware monitor that lives in the Windows system tray. Written in x64 assembly using FASM.

pugovki puts four numeric indicators in the tray: CPU usage, GPU usage, CPU temperature (when a supported motherboard sensor is available) and GPU temperature. You can hide any indicator you don't need. Hover over one to see its value, units or an explanation of why a reading is unavailable.

The name comes from the Russian word *пугoвки* (little buttons). It started as a reference to the tiny indicators in the system tray.

The executable is 24,064 bytes (23.5 KiB). No installer, bundled drivers, language runtime or third-party monitoring service is needed.

## Download and run

Download the portable build from [GitHub Releases](https://github.com/bromdihydrochlorphenylbenzodiazepine/pugovki/releases).

1. Extract `pugovki-x64.zip` into a folder.
2. Keep `pugovki.exe` and `pugovki.ini` together.
3. Run `pugovki.exe` as a regular user.
4. Right-click a tray icon to open the settings menu.

Windows may place some icons in the tray overflow area. You can change which indicators are visible, their glyphs, colors and units. At least one icon must remain visible.

Changes take effect immediately. In a writable folder, settings are saved to `pugovki.ini`. If saving fails, changes remain active until the application exits.

When updating, keep your existing INI file if you've customized it.

## Hardware support

Target systems are Windows 10 and 11 (x64).

Each metric uses a separate Windows interface. If a source is unavailable, its indicator shows `N/A`. A reading of `0%` can be a perfectly valid idle reading.

| Metric | How it works | Limitations |
| --- | --- | --- |
| CPU usage | Windows `GetSystemTimes` | The first sample establishes a baseline. On systems with multiple processor groups, the result may cover only one group. |
| GPU usage | GPU Engine performance counters through PDH | Depends on Windows and graphics driver support. The busiest engine on the selected adapter is displayed. |
| GPU temperature | `D3DKMT` adapter performance data | Requires WDDM 2.4 or newer and a driver that exposes valid temperature and power information. |
| CPU temperature | GIGABYTE motherboard WMI | Requires a supported board, correct sensor mapping and working WMI access. |

### Tested hardware

The following system has been used to verify all four indicators:

- GIGABYTE Z690 GAMING X DDR4
- BIOS F30
- Intel Core i7-13700KF
- NVIDIA GeForce RTX 4080
- Windows 10 x64

The automatic CPU temperature profile selects sensor S2. Detection uses the SMBIOS revision string `x.x`, which does not distinguish individual physical PCB revisions.

### Other hardware and limitations

- GIGABYTE B760M D3HP, including the `-CF` alias, has a candidate S2 mapping based on [external Windows evidence](https://github.com/knupson/solarmax-cm-b600l-panel/blob/main/docs/hardware.md). It has not been tested with pugovki. BIOS and board revision coverage are unknown.
- ASUS PRIME B450M-A II and ROG STRIX B350-F GAMING currently have no supported CPU temperature mapping in pugovki.
- Radeon, Intel Arc and hybrid laptop configurations have not been fully verified.

An unknown motherboard is never automatically assigned sensor S2. Manual sensor selection is available for experimentation, but an unmapped channel is labelled `Thermal Sensor`, not `CPU Temperature`.

Only use a manual channel when its mapping has been verified for your motherboard and firmware. Some GIGABYTE firmware versions can return plausible but incorrect readings or fail WMI calls.

pugovki does not scan unknown sensors or substitute an ACPI thermal zone for a CPU package temperature.

## Configuration

Settings are stored in `pugovki.ini`. Edit the file in UTF-8 and select **Reload config** in the application to apply external changes.

The default temperature and GPU settings are:

```ini
[temperature]
source=auto
sensor=auto
cpu_warning=80
cpu_critical=95
gpu_warning=80
gpu_critical=90

[gpu]
adapter=auto
```

A few useful options:

- `update_interval_ms`: update interval from 250 to 10000 milliseconds.
- `source`: `auto`, `off` or `gigabyte`.
- `sensor`: `auto` or a manual channel from 0 to 5.
- `adapter`: `auto` or a zero-based DXGI adapter index.

WMI method calls are spaced at least one second apart. After three consecutive failures, the worker stops polling until a source reset or configuration reload.

Automatic GPU selection favors the physical DXGI adapter with the most dedicated video memory. An explicitly selected adapter has no fallback if it is unavailable.

### Display and appearance

Display options are available in the `[display]` section:

- Individual visibility switches for all four indicators.
- Glyph styles: `classic`, `pixel`, `pixel_bold`, `digital` and `modern`.
- Custom glyphs, including individual glyph overrides.
- Unit display modes: `always`, `auto` or `never`.

### Colors

The `[colors]` section supports these presets:

`ice_blue`, `sapphire`, `ocean`, `neon`, `monochrome`, `amber` and `custom`.

Custom colors use `#RRGGBB` notation. Warning and critical colors can be enabled with `thermal_colors=1`.

Temperature thresholds are configurable from 0 to 150 °C.

The INI parser accepts UTF-8, LF and CRLF line endings, a UTF-8 BOM and semicolon comments. The writer preserves unrelated keys and comments when saving settings.

## Implementation and privacy

pugovki is a native PE32+ Windows application built with FASM.

A Windows timer handles regular updates. An optional worker keeps blocking WMI calls away from the UI thread. The application reuses its drawing surface and skips unchanged icons.

There is no busy loop or timer-resolution adjustment.

The application has:

- No telemetry.
- No network connections.
- No automatic updater.
- No startup registration.
- No registry writes.
- No bundled hardware drivers.

It reads the Windows color theme. Its only application file writes are `pugovki.ini` and a temporary `pugovki.tmp` in the same folder when saving settings.

## Building from source

Requirements:

- Windows x64.
- Flat Assembler (FASM) 1.73.35.
- Its standard INCLUDE directory.
- 64-bit Python 3 for the test suite (tested with Python 3.13).

Set `FASM_HOME` to your extracted FASM directory, then run the following in Command Prompt from the repository root:

```bat
set "FASM_HOME=C:\path\to\fasm"
set "PATH=%FASM_HOME%;%PATH%"
set "INCLUDE=%FASM_HOME%\INCLUDE"
build.bat
```

The build produces `release/pugovki.exe`. It copies the default INI template only when `release/pugovki.ini` does not already exist.

The portable ZIP contains only `pugovki.exe` and `pugovki.ini` at its root.

FASM embeds the build time, so PE timestamps and checksums can differ between builds.

## Tests

No third-party Python packages are required.

From the repository root:

```bat
fasm -d TEST=1 src\main.asm tests\check.exe
python tests\verify.py
python tests\personalization.py
```

These tests cover PE layout, imports, unwind records, sensor arithmetic, mock WMI responses, INI handling, rendering and menu persistence.

Some shell interactions are simulated, including menu selection and Explorer acknowledgement.

For desktop checks, run Explorer and make sure no other pugovki instance is running:

```bat
python tests\smoke.py
python tests\lifecycle.py 60
python tests\portable.py
```

The lifecycle tests send simulated display, power and taskbar messages. `tests/standard.py` optionally checks launch with a restricted token.

`tests/f30.py` checks the specific GIGABYTE F30 firmware table and is only applicable to that firmware.

## License

MIT. See [LICENSE](LICENSE).

*Made for myself. Shared with everyone.*