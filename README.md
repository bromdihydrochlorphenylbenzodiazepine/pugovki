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

FASM 1.73.35 with standard includes.

```bat
build.bat
```

## License

[MIT](LICENSE)
