# pugovki

*little buttons for your hardware.*

pugovki shows CPU and GPU usage and temperatures in the Windows system tray.
The executable is 24,064 bytes.

## usage

[Download pugovki-x64.zip](https://github.com/bromdihydrochlorphenylbenzodiazepine/pugovki/releases/latest/download/pugovki-x64.zip)
for Windows 10/11 x64. Extract it and run `pugovki.exe`.

Right-click a tray icon to change its appearance or visibility.
Settings are saved in `pugovki.ini`.

## hardware

CPU temperature comes from a sensor on supported GIGABYTE motherboards.
It may differ from the CPU package temperature.
GPU readings depend on driver support. Unavailable readings show `N/A`.

## build

Extract FASM 1.73.35 with its standard includes.
Open Command Prompt in the repository root and adjust `FASM_HOME` below.

```bat
set "FASM_HOME=C:\path\to\fasm"
set "PATH=%FASM_HOME%;%PATH%"
set "INCLUDE=%FASM_HOME%\INCLUDE"
build.bat
```

The build produces `release\pugovki.exe`. Only the tests require 64-bit Python 3.

[MIT](LICENSE)
