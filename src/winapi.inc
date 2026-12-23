section '.idata' import data readable
  library kernel32,'kernel32.dll',\
          user32,'user32.dll',\
          shell32,'shell32.dll',\
          gdi32,'gdi32.dll',\
          advapi32,'advapi32.dll',\
          dxgi,'dxgi.dll',\
          cfgmgr32,'cfgmgr32.dll',\
          ole32,'ole32.dll',\
          oleaut32,'oleaut32.dll',\
          pdh,'pdh.dll'
  import ole32,\
    CoInitializeEx,'CoInitializeEx',\
    CoUninitialize,'CoUninitialize',\
    CoCreateInstance,'CoCreateInstance',\
    CoSetProxyBlanket,'CoSetProxyBlanket'
  import oleaut32,\
    SysAllocString,'SysAllocString',\
    SysFreeString,'SysFreeString',\
    VariantClear,'VariantClear'
  import cfgmgr32,\
    CM_Locate_DevNodeW,'CM_Locate_DevNodeW',\
    CM_Get_DevNode_Registry_PropertyW,'CM_Get_DevNode_Registry_PropertyW'
  import kernel32,\
    CreateThread,'CreateThread',\
    CreateEventW,'CreateEventW',\
    SetEvent,'SetEvent',\
    WaitForSingleObject,'WaitForSingleObject',\
    lstrcmpiW,'lstrcmpiW',\
    Sleep,'Sleep',\
    GetStdHandle,'GetStdHandle',\
    WriteFile,'WriteFile',\
    GetModuleHandleW,'GetModuleHandleW',\
    GetProcAddress,'GetProcAddress',\
    ExitProcess,'ExitProcess',\
    CloseHandle,'CloseHandle',\
    CreateMutexW,'CreateMutexW',\
    GetLastError,'GetLastError',\
    GetSystemTimes,'GetSystemTimes',\
    GetSystemFirmwareTable,'GetSystemFirmwareTable',\
    GetTickCount64,'GetTickCount64',\
    GetModuleFileNameW,'GetModuleFileNameW',\
    CreateFileW,'CreateFileW',\
    FlushFileBuffers,'FlushFileBuffers',\
    MoveFileExW,'MoveFileExW',\
    DeleteFileW,'DeleteFileW',\
    ReadFile,'ReadFile',\
    GetFileSizeEx,'GetFileSizeEx'
  import user32,\
    GetMenuState,'GetMenuState',\
    RegisterClassW,'RegisterClassW',\
    UnregisterClassW,'UnregisterClassW',\
    CreateWindowExW,'CreateWindowExW',\
    DestroyWindow,'DestroyWindow',\
    DefWindowProcW,'DefWindowProcW',\
    RegisterWindowMessageW,'RegisterWindowMessageW',\
    GetMessageW,'GetMessageW',\
    DispatchMessageW,'DispatchMessageW',\
    PostQuitMessage,'PostQuitMessage',\
    SetTimer,'SetTimer',\
    KillTimer,'KillTimer',\
    DestroyIcon,'DestroyIcon',\
    CreateIconIndirect,'CreateIconIndirect',\
    GetSystemMetrics,'GetSystemMetrics',\
    SetProcessDPIAware,'SetProcessDPIAware',\
    WindowFromPoint,'WindowFromPoint',\
    CreatePopupMenu,'CreatePopupMenu',\
    AppendMenuW,'AppendMenuW',\
    SetForegroundWindow,'SetForegroundWindow',\
    TrackPopupMenu,'TrackPopupMenu',\
    DestroyMenu,'DestroyMenu',\
    GetCursorPos,'GetCursorPos',\
    PostMessageW,'PostMessageW'
  import shell32,\
    Shell_NotifyIconW,'Shell_NotifyIconW',\
    Shell_NotifyIconGetRect,'Shell_NotifyIconGetRect'
  import gdi32,\
    CreateDIBSection,'CreateDIBSection',\
    CreateBitmap,'CreateBitmap',\
    DeleteObject,'DeleteObject'
  import advapi32,\
    RegGetValueW,'RegGetValueW'
  import dxgi,\
    CreateDXGIFactory1,'CreateDXGIFactory1'
  import pdh,\
    PdhOpenQueryW,'PdhOpenQueryW',\
    PdhAddEnglishCounterW,'PdhAddEnglishCounterW',\
    PdhCollectQueryData,'PdhCollectQueryData',\
    PdhGetFormattedCounterArrayW,'PdhGetFormattedCounterArrayW',\
    PdhCloseQuery,'PdhCloseQuery'
