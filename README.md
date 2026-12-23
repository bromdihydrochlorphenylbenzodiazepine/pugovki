# pugovki

*little buttons for your hardware.*

A tiny Windows tray hardware monitor written in x64 assembly (FASM).

24,064 bytes. No installer, bundled drivers or external runtime dependencies.

## Download

[Latest release](https://github.com/bromdihydrochlorphenylbenzodiazepine/pugovki/releases/latest)

Extract the archive and run `pugovki.exe`.

Right-click any tray icon to change its appearance or visibility. Settings are stored in `pugovki.ini`.

## Features

- CPU and GPU usage
- CPU and GPU temperatures
- Customizable glyphs, colors and units
- Configurable update interval

## Compatibility

Windows 10/11 x64.

CPU temperature currently supports select GIGABYTE motherboards. GPU readings depend on driver support. Unavailable readings are shown as `N/A`.

## Build

From the repository root in Command Prompt, set the path to FASM 1.73.35 and its standard includes.

```bat
set "FASM_HOME=C:\path\to\fasm"
set "PATH=%FASM_HOME%;%PATH%"
set "INCLUDE=%FASM_HOME%\INCLUDE"
build.bat
```

The build produces `release\pugovki.exe`. Only the tests require 64-bit Python 3.

## License

[MIT](LICENSE)
