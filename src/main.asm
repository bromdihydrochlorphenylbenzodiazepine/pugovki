format PE64 GUI 6.0 NX
match =1, TEST { entry testStart }
match =TEST, TEST { entry start }
include 'macro/import64.inc'
include 'encoding/utf8.inc'
include 'constants.inc'
MENU_TEST = 0
match =1, MENUTEST { MENU_TEST = 1 }
PRIVATE_GUI = 0
match =1, PRIVATE { PRIVATE_GUI = 1 }
; Expose the last WMI HRESULT only to the hardware test.
macro recordResult { match =1, LIVE \{ mov [liveStatus],eax \} }

section '.text' code readable executable
frame start
    xor ecx,ecx
    xor edx,edx
    lea r8,[instanceName]
    call [CreateMutexW]
    test rax,rax
    jz .failed
    mov [mutex],rax
    call [GetLastError]
    cmp eax,183                        ; ERROR_ALREADY_EXISTS
    je .close
    call detectHardware
    call initDpi
    call readTheme
    xor ecx,ecx
    call [GetModuleHandleW]
    test rax,rax
    jz .close
    mov [wc+24],rax
    lea rcx,[taskbarName]
    call [RegisterWindowMessageW]
    test eax,eax
    jz .close
    mov [taskbarMessage],eax
    lea rcx,[wc]
    call [RegisterClassW]
    test ax,ax
    jz .close
    xor ecx,ecx
    lea rdx,[className]
    xor r8d,r8d
    xor r9d,r9d
    mov [rsp+32],rcx
    mov [rsp+40],rcx
    mov [rsp+48],rcx
    mov [rsp+56],rcx
    mov [rsp+64],rcx
    mov [rsp+72],rcx
    mov rax,[wc+24]
    mov [rsp+80],rax
    mov [rsp+88],rcx
    call [CreateWindowExW]
    test rax,rax
    jz .unregister
    mov [window],rax
    mov [nid+NID_HWND],rax
    mov dword [nid],NID_SIZE
    mov dword [nid+NID_FLAGS],NIF_MESSAGE or NIF_ICON or NIF_TIP
    mov dword [nid+NID_MESSAGE],WM_TRAY
    call reload
.loop:
    lea rcx,[msg]
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call [GetMessageW]
    test eax,eax
    jz .unregister
    js .error
    lea rcx,[msg]
    call [DispatchMessageW]
    jmp .loop
.error:
    mov rcx,[window]
    call [DestroyWindow]
.unregister:
    call stopGsa
    lea rcx,[className]
    mov rdx,[wc+24]
    call [UnregisterClassW]
.close:
    mov rcx,[mutex]
    call [CloseHandle]
    xor ecx,ecx
    jmp .exit
.failed:
    mov ecx,1
.exit:
    call [ExitProcess]
finish start

frame windowProc
    ; Shell and driver calls may dispatch sent messages synchronously.
    ; Defer a close until it cannot invalidate a live query or HICON.
    cmp edx,WM_CLOSE
    jne .dispatch
    cmp byte [busy],0
    je .default
    mov byte [closePending],1
    jmp .ok
.dispatch:
    cmp edx,WM_DESTROY
    je .destroy
    cmp edx,WM_GSA
    je .reading
    cmp edx,WM_TIMER
    je .tick
    cmp edx,[taskbarMessage]
    je .explorer
    cmp edx,WM_SETTINGCHANGE
    je .theme
    cmp edx,WM_THEMECHANGED
    je .theme
    cmp edx,WM_DPICHANGED
    je .theme
    cmp edx,WM_DISPLAYCHANGE
    je .reset
    cmp edx,WM_POWERBROADCAST
    je .power
    cmp edx,WM_TRAY
    jne .default
    cmp r9d,WM_RBUTTONUP
    jne .ok
    cmp byte [busy],0
    jne .ok
    cmp byte [inMenu],0
    jne .ok
    mov byte [inMenu],1
    call menu
    mov byte [inMenu],0
    jmp .ok
.default:
    call [DefWindowProcW]
    jmp .return
.theme:
    call readTheme
    call invalidateTray
    cmp byte [busy],0
    jne .ok
    cmp [window],0
    je .ok
    cmp byte [closing],0
    jne .ok
    mov byte [busy],1
    call showTray
    jmp .release
.power:
    cmp r8d,4                         ; PBT_APMSUSPEND
    je .suspend
    cmp r8d,18                        ; PBT_APMRESUMEAUTOMATIC
    je .reset
    cmp r8d,7
    jne .ack
.reset:
    mov byte [suspended],0
    mov byte [resetPending],1
    call update
    jmp .ack
.suspend:
    mov byte [suspended],1
    mov byte [resetPending],1
    call update
.ack:
    mov eax,1
    jmp .return
.reading:
    cmp byte [busy],0
    jne .ok
    cmp byte [closing],0
    jne .ok
    mov byte [busy],1
    call collectGsa
    call showTray
.release:
    mov byte [busy],0
    cmp byte [closePending],0
    je .ok
    mov rcx,[window]
    call [DestroyWindow]
    jmp .ok
.explorer:
    mov byte [trayPending],1
.tick:
    call update
.ok:
    xor eax,eax
.return:
    add rsp,104
    ret
.destroy:
    mov byte [closing],1
    mov edx,1
    call [KillTimer]
    call resetSensors
    call removeTray
    call freeSurface
    xor ecx,ecx
    call [PostQuitMessage]
    xor eax,eax
finish windowProc

frame armTimer
    mov rcx,[window]
    mov edx,1                     ; replace the same HWND timer
    mov r8d,[interval]
    xor r9d,r9d
    call [SetTimer]
finish armTimer

frame reload
    mov byte [busy],1
    mov rax,qword [adapterIndex]
    mov [rsp+96],rax
    mov rax,qword [gsaSource]
    mov [rsp+88],rax
    call enabledMask
    mov [rsp+80],eax
    call loadConfig
    cmp byte [inMenu],0
    je .start
    ; An explicit reload restores individual glyphs for this session.
    mov rax,qword [metricStyles]
    and rax,qword [metricStyles+8]
    cmp rax,-1
    je .compare
    mov [glyphStyle],5
.compare:
    mov eax,[interval]
    cmp eax,[rsp+100]
    je .sources
    call armTimer
    test rax,rax
    jnz .sources
    mov eax,[rsp+100]
    mov [interval],eax
.sources:
    call enabledMask
    xor eax,[rsp+80]
    mov edx,[adapterIndex]
    cmp edx,[rsp+96]
    je .cpu
    mov [selectedLuid],0
    or eax,12
.cpu:
    mov rdx,qword [gsaSource]
    cmp rdx,[rsp+88]
    jne .restart
    cmp [failCount],0
    je .apply
.restart:
    or eax,1
.apply:
    call changeSources
    call invalidateTray
    call showTray
    mov byte [busy],0
    cmp byte [closePending],0
    jne .stop
    jmp .done
.start:
    call selectChannel
    call armTimer
    mov byte [busy],0
    test rax,rax
    jz .stop
    call update
    jmp .done
.stop:
    mov rcx,[window]
    call [DestroyWindow]
.done:
finish reload

frame update
    cmp byte [closing],0
    jne .done
    cmp byte [busy],0
    jne .done
    mov byte [busy],1
    cmp byte [resetPending],0
    je .tray
    mov byte [resetPending],0
    call resetSensors
.tray:
    cmp byte [trayPending],0
    je .poll
    mov byte [trayPending],0
    mov dword [present],0
    call readTheme
.poll:
    cmp byte [suspended],0
    jne .draw
    call sample
.draw:
    call showTray
    mov byte [busy],0
    cmp byte [closePending],0
    je .done
    mov rcx,[window]
    call [DestroyWindow]
.done:
finish update

include 'config.asm'
include 'save.asm'
include 'hardware.asm'
include 'cpu.asm'
include 'gpu.asm'
include 'gsa.asm'
include 'sensors.asm'
include 'display.asm'
include 'render.asm'
include 'tray.asm'
match =1, TEST { include '../tests/check.asm' }

section '.rdata' data readable
align 8
locatorClass dd 4590F811h
    dw 1D3Ah,11D0h
    db 89h,1Fh,0,0AAh,0,4Bh,2Eh,24h
locatorIID dd 0DC12A687h
    dw 737Fh,11CFh
    db 88h,4Dh,0,0AAh,0,4Bh,2Eh,24h
gsaNamespace du 'ROOT\WMI',0
gsaClass du 'GSA1_ACPIMethod',0
gsaMethod du 'ZFCGetCurrentTemp',0
gsaPath du '__RELPATH',0
gsaId du 'id',0
gsaReturn du 'ReturnValue',0
gsaValue du 'value',0
thermalTitle du 'Thermal Sensor: ',0
sourceLine du 10,'Source: Gigabyte ',0B7h,' Sensor ',0
methodIdName du 'WmiMethodId',0
gigabyteName db 'gigabyte technology co., ltd.',0,0
include 'boards.inc'
align 2
guidKey du 'guid',0
gigabyteGuid du 'DEADBEEF-2001-0000-00A0-C90629100000',0
noMapping du 10,'No verified CPU channel',0
noReading du 10,'WMI unavailable or invalid data',0
oldReading du 10,'Reading expired',0
disabledTip du 10,'Disabled',0
align 2
tempName du 'pugovki.tmp',0
TEMP_NAME_LEN = ($-tempName)/2
iniName du 'pugovki.ini',0
INI_NAME_LEN = ($-iniName)/2
if INI_NAME_LEN <> TEMP_NAME_LEN
    err
end if
boolNames db '0',0,'1',0
menuBases db 64,16,32,48
sections db '[general]',0
displayHeader db '[display]',0
colorsHeader db '[colors]',0
    db '[temperature]',0,'[gpu]',0,0
autoKey db 'auto',0,0
; Entries follow config layout. groups stores section ordinals.
keys db 'adapter',0,'update_interval_ms',0
     db 'cpu_temperature',0,'cpu_usage',0,'gpu_temperature',0,'gpu_usage',0,'show_units',0
     db 'cpu',0,'gpu',0,'cpu_light',0,'gpu_light',0
     db 'warning',0,'critical',0,'unavailable',0,'thermal_colors',0
     db 'cpu_warning',0,'cpu_critical',0,'gpu_warning',0,'gpu_critical',0,'source',0,'sensor',0
     db 'unit_position',0,'glyph',0
     db 'cpu_temperature_glyph',0,'cpu_usage_glyph',0,'gpu_temperature_glyph',0,'gpu_usage_glyph',0,0
colorKeys db 'cpu_temperature',0,'cpu_usage',0,'gpu_temperature',0,'gpu_usage',0
          db 'cpu_temperature_light',0,'cpu_usage_light',0,'gpu_temperature_light',0,'gpu_usage_light',0,0
presetKey db 'preset',0,0
visualKeys db 'glyph_style',0
legacyPresetKey db 'color_preset',0,'units_mode',0,0
presetNames db 'ice_blue',0,'sapphire',0,'ocean',0,'neon',0,'monochrome',0,'amber',0,'custom',0,0
oldPreset db 'arctic',0,0
unitNames db 'always',0,'auto',0,'never',0,0
styles db 'classic',0,'pixel',0,'pixel_bold',0,'digital',0,'modern',0,'custom',0,0
align 8
visualLists dq styles,presetNames,unitNames
; Each row is CPU/GPU dark followed by CPU/GPU light.
presets dd 67E8F9h,60A5FAh,07677Eh,2458ADh
        dd 818CF8h,38BDF8h,4338CAh,075985h
        dd 2DD4BFh,38BDF8h,0F766Eh,0369A1h
        dd 4ADE80h,22D3EEh,15803Dh,0E7490h
        dd 0E5E7EBh,0A1A1AAh,1F2937h,52525Bh
        dd 0FDE68Ah,0FB923Ch,854D0Eh,9A3412h
menuLabels du 'Visible icons',0,'CPU Temperature',0,'CPU Usage',0,'GPU Temperature',0,'GPU Usage',0,0
           du 'Glyph style',0,'Classic',0,'Pixel',0,'Pixel Bold',0,'Digital',0,'Modern',0,'Mixed (INI)',0,0
           du 'Color preset',0,'Ice Blue',0,'Sapphire',0,'Ocean',0,'Neon',0,'Monochrome',0,'Amber',0,'Custom (INI)',0,0
           du 'Show units',0,'Always',0,'Automatic',0,'Never',0,0
positions db 'top_right',0,'inline',0,0
inheritKey db 'inherit',0,0
groups db 5,1, 2,2,2,2,2, 3,3,3,3,3,3,3,3, 4,4,4,4,4,4, 2,2,2,2,2,2
sources db 'off',0,'gigabyte',0,'auto',0,0
align 4
defaults dd -1,1000,1,1,1,1,1
    dd 67E8F9h,60A5FAh,087E99h,2458ADh,0FBBF24h,0F87171h,808080h,0
    dd 80,95,80,90,0,AUTO_SENSOR
    dd 0,0,12 dup -1,5,6,-1
CONFIG_BYTES = $-defaults
align 2
if PRIVATE_GUI
instanceName du 'Local\pugovki.PrivateTest.x64',0
className du 'pugovki.PrivateTest',0
else
instanceName du 'Local\pugovki.HardwareMonitor.x64',0
className du 'pugovki.Tray',0
end if
taskbarName du 'TaskbarCreated',0
reloadText du 'Reload config',0
exitText du 'Exit',0
userName du 'user32.dll',0
themePath du 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize',0
themeValue du 'SystemUsesLightTheme',0
cpuTempText du 'CPU Temperature: ',0
cpuUsageText du 'CPU Usage: ',0
gpuTempText du 'GPU Temperature: ',0
gpuUsageText du 'GPU Usage: ',0
staleText du ' (stale)',0
align 8
titles dq cpuTempText,cpuUsageText,gpuTempText,gpuUsageText
font:
    db 14,17,17,17,17,17,14,0
    db 4,12,4,4,4,4,31,0
    db 30,1,1,14,16,16,31,0
    db 30,1,1,14,1,1,30,0
    db 2,6,10,18,31,2,2,0
    db 31,16,16,30,1,1,30,0
    db 14,16,16,30,17,17,14,0
    db 31,1,2,4,8,8,8,0
    db 14,17,17,14,17,17,14,0
    db 14,17,17,15,1,1,14,0
    include 'glyphs.inc'
compactNA:
    db 9,13,13,11,11,9,9,0
    db 1,1,2,2,4,8,8,0
    db 6,9,9,15,9,9,9,0
commonGlyphs:
    db 17,25,25,21,19,19,17,0
    db 1,1,2,4,8,16,16,0
    db 14,17,17,31,17,17,17,0
    db 25,26,4,11,19,0,0,0
    db 14,17,17,17,14,0,0,0
contextName db 'SetProcessDpiAwarenessContext',0
dpiName db 'GetDpiForWindow',0
metricName db 'GetSystemMetricsForDpi',0
align 2
gdiName du 'gdi32.dll',0
parameters du 'Device Parameters',0
openName db 'D3DKMTOpenAdapterFromLuid',0
closeName db 'D3DKMTCloseAdapter',0
queryName db 'D3DKMTQueryAdapterInfo',0
align 2
counterPath du '\GPU Engine(*)\Utilization Percentage',0
pidPrefix db 'pid_',0
luidPrefix db '_luid_',0
enginePrefix db 'phys_0_eng_',0
typePrefix db '_engtype_',0
align 8
factoryIID dd 770AAE78h
    dw 0F26Fh,4DBAh
    db 0A8h,29h,25h,3Ch,83h,0D1h,0B3h,87h
hundred dq 100.0
half dq 0.5

align 4
unwind db 1,4,1,0,4,0C2h,0,0       ; UWOP_ALLOC_SMALL, 12*8+8
data 3
    runtime start,windowProc,armTimer,reload,update,loadConfig,readIni,parseIni,saveSetting,detectHardware,parseFirmware,sampleCpu
    runtime resolveGdi,selectAdapter,openThermal,closeThermal,readThermal
    runtime findPowerNode,checkD0
    runtime closeCounters,openCounters,readCounters,busiest
    runtime stopGsa,collectGsa,pollGsa,gsaThread,disconnectGsa,checkSchema,connectGsa,readGsa
    runtime changeSources,resetSensors,sample
    runtime initDpi,readTheme,measureIcon,freeSurface,surface,raster
    runtime removeTray,showTray,menu
    match =1, TEST { runtime testStart }
end data

section '.data' data readable writeable
; WNDCLASSW (72 bytes)
wc dq 0,windowProc,0,0,0,0,0,0,className
values dd METRICS dup UNAVAILABLE
align 8
identifier: dq 40,0,0,0,0            ; NOTIFYICONIDENTIFIER
bmi: dd 40,0,0
     dw 1,32
     dd 0,0,0,0,0,0
align 8
iconInfo: dq 1,0
maskBitmap dq 0
colorBitmap dq 0
match =1, LIVE { liveStatus dd ?,? }
if MENU_TEST
staticClass du 'STATIC',0
align 8
menuCommand dd ?,?
menuChecks rd 1
end if
match =1, TEST { mockCase dd 0,0 }
gsaWake dq ?
gsaHandle dq ?
gsaStamp dq ?
gsaRetry dq ?
gsaNext dq ?
gsaEpoch dd ?
gsaQuit dd ?
gsaState dd ?
jobEpoch dd ?
jobIndex dd ?
jobResult dd ?
jobTick dq ?
jobRole dd ?
failCount dd ?
connectedEpoch dd ?
channel dd ?
sensorRole dd ?
align 8
gsaObjects:
services dq ?
inputObject dq ?
; Contiguous temporary references, released in reverse acquisition order.
locator dq ?
classObject dq ?
signature dq ?
outSignature dq ?
enumerator dq ?
gsaInstance dq ?
qualifiers dq ?
outputObject dq ?
gsaObjectsEnd:
namespaceBstr dq ?
classBstr dq ?
methodBstr dq ?
pathVariant rq 3
dataVariant rq 3
config:
adapterIndex rd 1
interval rd 1
enabled rd 4
showUnits rd 1
palette rd 4
warningColor rd 1
criticalColor rd 1
unavailableColor rd 1
thermal rd 1
limits rd 4
gsaSource rd 1
gsaSensor rd 1
unitPosition rd 1
globalStyle rd 1
metricStyles rd 4
metricColors rd 8
visual:
glyphStyle rd 1
colorPreset rd 1
unitsMode rd 1
KEY_POSITION = (unitPosition-config)/4
KEY_OVERRIDE = (metricColors-config)/4
if $-config <> CONFIG_BYTES
    err
end if
KEY_SOURCE = (gsaSource-config)/4
KEY_SENSOR = (gsaSensor-config)/4
KEY_ADAPTER = (adapterIndex-config)/4
KEY_INTERVAL = (interval-config)/4
KEY_COLOR = (palette-config)/4
KEY_THERMAL = (thermal-config)/4
dpiWindow dq ?
dpiMetric dq ?
pixels dq ?
digitStart dq ?
face dq ?
digits: rb 4
digitCount dd ?
unitWidth dd ?
unitLeft dd ?
gap dd ?
glyphTop dd ?
ink dd ?
light dd ?
side dd ?
shown: rd METRICS
zeroMask rb MAX_ICON*MAX_ICON/8
align 8
window dq ?
mutex dq ?
msg rb 48
nid: rb NID_SIZE
taskbarMessage dd ?
present rb METRICS
closing db ?
busy db ?
closePending db ?
inMenu db ?
resetPending db ?
trayPending db ?
suspended db ?
recoveredIcons db ?
baseline db ?
primed db ?
thermalUnsupported db ?
align 8
previous: rq 3
lastPeriod dd ?
align 8
lastTick dq ?
retryAt dq ?
selectedLuid dq ?
desc1: rb 312
queryInfo: rb 24
perfData: rb 64
queryAdapter dq ?
closeAdapter dq ?
pdhQuery dq ?
counter dq ?
totals: rq ENGINE_LIMIT
powerData: rb 56
powerNode dd ?
pnpPath rw 513
align 8
items: rb PDH_BYTES
iniPath rw PATH_CAP
tempPath rw PATH_CAP
saveCRLF db ?
align 8
editKey dq ?
editValue dq ?
editStart dq ?
editEnd dq ?
editSection dd ?
align 8
sectionEnd dq ?
skipBytes rb INI_CAP/8
iniBuffer rb INI_CAP+1
original rb INI_CAP+1
patched rb INI_CAP+64
align 8
biosVersion dq ?
manufacturer dq ?
boardProduct dq ?
boardVersion dq ?
boardSeen dd ?
knownBoard dd ?
gigabyteBoard dd ?
firmware rb FIRMWARE_CAP
include 'winapi.inc'
section '.reloc' fixups data readable discardable
