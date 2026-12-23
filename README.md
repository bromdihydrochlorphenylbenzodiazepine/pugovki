# pugovki

*little buttons for your hardware.*

A lightweight native x64 assembly hardware monitor for the Windows system tray.

The name comes from the Russian word for little buttons, inspired by the four tiny hardware indicators in the Windows system tray.

Four numeric icons show CPU usage, GPU usage and, where available, CPU and GPU temperatures. Each icon can be hidden separately. Hover for a reading with units or an explanation of missing data.

The **23.5 KiB** executable (24,064 bytes with FASM 1.73.35) uses Windows APIs directly. There is no installer, language runtime, bundled driver or companion monitoring service.

## Getting started

1. Extract `pugovki-x64.zip` into a folder you trust. Keep pugovki.exe and pugovki.ini together.
2. Run pugovki.exe as a regular user. Windows may put icons in the tray overflow.
3. Right-click any icon to change visibility, glyphs, colors or units. At least one icon stays visible. Choose **Exit** to stop monitoring.

Menu changes take effect immediately. In a writable folder they are saved beside the executable. If saving fails, changes last for the current session. When upgrading, keep your own INI. If it has a different name, rename it to `pugovki.ini` before starting the app.

## Requirements and hardware support

Target systems are Windows 10 and 11 x64. No third-party hardware monitor is required. Each source can fail independently. An unavailable reading appears as N/A. A real idle reading can be 0%.

| Metric | Source and limitations |
| --- | --- |
| CPU usage | GetSystemTimes deltas. The first sample establishes a baseline. On machines with multiple processor groups the result can cover only one group. |
| GPU usage | Windows GPU Engine performance counters via PDH. Requires driver and OS counter support. pugovki sums process contributions for each engine and shows the busiest engine on physical index 0 of the selected adapter. |
| GPU temperature | D3DKMT adapter performance data on WDDM 2.4 or newer. A capable driver must report a valid temperature and sufficient power information. A PnP snapshot cannot guarantee that a sleeping GPU stays asleep. |
| CPU temperature | A motherboard sensor through GIGABYTE WMI. Windows has no universal standard CPU package temperature API. Firmware, sensor mapping and WMI permissions all matter. |

**Hardware evidence**

- The owner verified all four readings on Windows 10 x64 with a GIGABYTE Z690 GAMING X DDR4, BIOS F30, Core i7-13700KF and RTX 4080. Automatic selection requires the SMBIOS revision string x.x and uses S2. This string does not distinguish physical board revisions.
- GIGABYTE B760M D3HP (including the -CF alias) also maps to S2 based on [external Windows evidence](https://github.com/knupson/solarmax-cm-b600l-panel/blob/main/docs/hardware.md). pugovki has not been tested on this board. BIOS and revision coverage are unknown.
- ASUS PRIME B450M-A II and ROG STRIX B350-F GAMING have no supported CPU temperature source. Other Windows GPUs may expose the required interfaces. Radeon, Intel Arc and hybrid laptop configurations remain unverified.

An unknown board never gets an automatic S2 assignment. A manual channel is labeled **Thermal Sensor** unless it matches a known CPU mapping. Only use manual selection with a verified firmware mapping. Some GIGABYTE firmware reports plausible but incorrect readings or fails the WMI call. pugovki never scans channels or substitutes an ACPI zone for CPU temperature.

## Configuration

Edit [pugovki.ini](pugovki.ini) in UTF-8, then select **Reload config**. The excerpt below shows the shipped sensor settings.

~~~ini
[general]
update_interval_ms=1000

[temperature]
source=auto
sensor=auto
cpu_warning=80
cpu_critical=95
gpu_warning=80
gpu_critical=90

[gpu]
adapter=auto
~~~

- The update interval is 250–10000 ms. WMI method calls are spaced at least one second apart. After three failures the worker stops polling until a source reset or reload.
- Use source=off to disable board polling. On compatible GIGABYTE boards, source=gigabyte and a numeric sensor from 0 to 5 request one specific input. Without an INI, board polling defaults to off.
- Automatic GPU selection favors the physical DXGI adapter with the most dedicated video memory. Set adapter to a zero-based DXGI index to pin it. An unavailable explicit index has no fallback.
- In [display], visibility keys take 0 or 1. Set glyph_style to classic, pixel, pixel_bold, digital or modern. With glyph_style=custom, use glyph as the base and keys such as cpu_usage_glyph for individual icons. Reload restores individual overrides for the session. Set units_mode to always, auto (single digits) or never.
- In [colors], preset accepts ice_blue, sapphire, ocean, neon, monochrome, amber or custom. Custom colors use #RRGGBB. For example, gpu_usage_light overrides gpu_light for the light theme. Set thermal_colors=1 to apply warning and critical colors. Thresholds are in °C from 0 to 150, with warning below critical.

The parser accepts a UTF-8 BOM, LF or CRLF and semicolon comments. A file larger than 64 KiB or containing NUL is ignored. The writer preserves unrelated keys and comments, then checks the original again before replacing it. Avoid editing the file while changing settings in the menu.

## Design and privacy

FASM produces a single PE32+ GUI executable. A timer drives the hidden window. One optional worker keeps blocking WMI calls off the UI thread. pugovki reuses the drawing surface and skips unchanged icons. It uses no busy loop or timer resolution adjustment.

pugovki has no telemetry, network calls, updater, startup registration or registry writes. It reads the Windows color theme. Its only application file writes are pugovki.ini and a temporary pugovki.tmp in the same folder when saving menu choices.

## Build from source

Use the Windows distribution of flat assembler **1.73.35** with its standard INCLUDE directory (macro/import64.inc and encoding/utf8.inc). In Command Prompt, set FASM_HOME to your extracted FASM directory and run these commands from the repository root.

~~~bat
set "PATH=%FASM_HOME%;%PATH%"
set "INCLUDE=%FASM_HOME%\INCLUDE"
build.bat
~~~

The build creates `release/pugovki.exe` and copies the template only if `release/pugovki.ini` is absent. The portable archive `release/pugovki-x64.zip` contains just these two files at its root. FASM embeds the build time, so the PE timestamp and checksum can differ across builds.

## Tests

Use 64-bit Python 3 (tested with 3.13) and the same FASM environment. No pip packages are needed.

~~~bat
fasm -d TEST=1 src\main.asm tests\check.exe
python tests\verify.py
python tests\personalization.py
~~~

These check the PE layout, imports, unwind records, sensor arithmetic, mock WMI responses, INI handling, rendering and menu persistence. Menu selection and shell acknowledgement are simulated. The optional tests/preview.py generates local raster samples.

Run desktop checks with Explorer available and no other pugovki instance running. Use the original release configuration. The portable test temporarily restricts writes in its own disposable directory.

~~~bat
python tests\smoke.py
python tests\lifecycle.py 60
python tests\portable.py
~~~

Lifecycle tests send simulated display, power and taskbar messages. The optional tests/standard.py checks launch with a restricted token. The hardware-specific f30.py checks the exact F30 firmware table and is only applicable to that firmware.

## License

The owner has not selected a license for this repository.

*made for myself. shared with everyone.*
