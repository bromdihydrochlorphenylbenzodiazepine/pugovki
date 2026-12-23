WM_DESTROY = 2
WM_CLOSE = 10h
WM_SETTINGCHANGE = 1Ah
WM_DISPLAYCHANGE = 7Eh
WM_TIMER = 113h
WM_POWERBROADCAST = 218h
WM_DPICHANGED = 2E0h
WM_THEMECHANGED = 31Ah
WM_GSA = 8002h
WM_TRAY = 8001h
WM_RBUTTONUP = 205h
NIM_DELETE = 2
NIF_MESSAGE = 1
NIF_ICON = 2
NIF_TIP = 4
; shellapi.h NOTIFYICONDATAW x64, alignment 8
NID_SIZE = 976
NID_HWND = 8
NID_ID = 16
NID_FLAGS = 20
NID_MESSAGE = 24
NID_ICON = 32
NID_TIP = 40
AUTO_SENSOR = 6
ROLE_NONE = 0
ROLE_BOARD_CPU = 1
ROLE_UNKNOWN = 2
UNAVAILABLE = -1
STALE = -2
DIRTY = -3
METRICS = 4
CPU_TEMP = 0
CPU_USAGE = 4
GPU_TEMP = 8
GPU_USAGE = 12

; Every non-leaf uses only volatile registers and the same frame.
; [rsp+0..31] home, [32..95] arguments 5..12, [96..103] local.
macro frame name {
  name:
    sub rsp,104
}
macro finish name {
    add rsp,104
    ret
  name#_end:
}
macro runtime [name] {
  dd rva name, rva name#_end, rva unwind
}
