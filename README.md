# pugovki

*little buttons for your hardware.*

[![License: GPL-3.0-only](https://img.shields.io/badge/License-GPL--3.0--only-blue.svg)](https://www.gnu.org/licenses/gpl-3.0.html)

A Windows tray hardware monitor written in x86-64 assembly (FASM). 23.5 KiB, portable, no bundled drivers or external runtime dependencies.

![Tray indicators and settings menu](preview.png)

[Download latest release](https://github.com/bromdihydrochlorphenylbenzodiazepine/pugovki/releases/latest/download/pugovki-x64.zip)

## Usage

Extract the archive and run `pugovki.exe`. Right-click a tray icon to change its visibility, glyphs, colors or units. Settings and the update interval are stored in `pugovki.ini`.

Windows 10/11 x64. CPU and GPU usage, GPU temperature and CPU temperature where supported. CPU temperature is a motherboard sensor reading available on select GIGABYTE boards, not necessarily CPU package temperature. GPU readings depend on the driver. Missing readings show `N/A`.

## Build

FASM 1.73.35 with standard includes. In CMD, adjust the FASM path and run:

```bat
set "PATH=C:\fasm;%PATH%"
set "INCLUDE=C:\fasm\INCLUDE"
build.bat
```

Python is only needed for tests.

## License

This project is licensed under the **GNU General Public License v3.0 only**.

See [LICENSE](LICENSE) for the full license text.
