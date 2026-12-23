@echo off
setlocal
cd /d "%~dp0" || exit /b 1
where fasm.exe >nul 2>nul || (
    echo FASM not found. Add its directory to PATH and set INCLUDE. 1>&2
    exit /b 1
)
if not exist release\ mkdir release || exit /b 1
fasm.exe src\main.asm release\pugovki.exe || exit /b 1
if not exist release\pugovki.ini copy /b pugovki.ini release\pugovki.ini >nul || exit /b 1
exit /b 0
