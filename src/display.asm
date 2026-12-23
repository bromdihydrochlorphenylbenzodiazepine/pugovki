; Resolve optional User32 exports for early Windows 10 builds.
frame initDpi
    lea rcx,[userName]
    call [GetModuleHandleW]
    test rax,rax
    jz .fallback
    mov [rsp+96],rax
    mov rcx,rax
    lea rdx,[dpiName]
    call [GetProcAddress]
    mov [dpiWindow],rax
    mov rcx,[rsp+96]
    lea rdx,[metricName]
    call [GetProcAddress]
    mov [dpiMetric],rax
    mov rcx,[rsp+96]
    lea rdx,[contextName]
    call [GetProcAddress]
    test rax,rax
    jz .fallback
    mov rcx,-4                        ; PER_MONITOR_AWARE_V2
    call rax
    test eax,eax
    jnz .done
.fallback:
    call [SetProcessDPIAware]
.done:
finish initDpi

frame readTheme
    mov rcx,-2147483647               ; HKEY_CURRENT_USER
    lea rdx,[themePath]
    lea r8,[themeValue]
    mov r9d,10h                       ; RRF_RT_REG_DWORD
    mov qword [rsp+32],0
    lea rax,[rsp+72]
    mov [rsp+40],rax
    mov dword [rsp+80],4
    lea rax,[rsp+80]
    mov [rsp+48],rax
    call [RegGetValueW]
    mov dword [light],0
    test eax,eax
    jnz .done
    cmp dword [rsp+72],1
    sete byte [light]
.done:
finish readTheme

; Explorer controls the slot. Use the DPI of a window under a real
; tray icon, never the rectangle width (it includes shell padding).
SM_CXSMICON = 49
MAX_ICON = 128
frame measureIcon
    cmp qword [dpiWindow],0
    je .system
    cmp qword [dpiMetric],0
    je .system
    mov rax,[window]
    mov [identifier+8],rax
    mov dword [identifier+16],1
.next:
    mov eax,[identifier+16]
    lea rdx,[present]
    cmp byte [rdx+rax-1],0
    je .skip
    lea rcx,[identifier]
    lea rdx,[rsp+48]
    call [Shell_NotifyIconGetRect]
    test eax,eax
    jnz .skip
    mov eax,[rsp+48]
    add eax,[rsp+56]
    sar eax,1
    mov [rsp+64],eax
    mov eax,[rsp+52]
    add eax,[rsp+60]
    sar eax,1
    mov [rsp+68],eax
    mov rcx,[rsp+64]
    call [WindowFromPoint]
    test rax,rax
    jz .skip
    mov rcx,rax
    call [dpiWindow]
    test eax,eax
    jz .skip
    mov edx,eax
    mov ecx,SM_CXSMICON
    call [dpiMetric]
    test eax,eax
    jnz .size
.skip:
    inc dword [identifier+16]
    cmp dword [identifier+16],METRICS
    jbe .next
.system:
    mov ecx,SM_CXSMICON
    call [GetSystemMetrics]
.size:
    cmp eax,16
    jae .cap
    mov eax,16
.cap:
    cmp eax,MAX_ICON
    jbe .done
    mov eax,MAX_ICON
.done:
finish measureIcon
