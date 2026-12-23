enabledMask:
    movups xmm0,dqword [enabled]
    pslld xmm0,31
    movmskps eax,xmm0
    ret

; EAX bit mask of metrics whose configuration changed.
frame changeSources
    mov [rsp+96],eax
    test al,1
    jz .usage
    inc [gsaEpoch]
    mov [gsaRetry],0
    mov [failCount],0
    mov [gsaStamp],0
    mov dword [values+CPU_TEMP],UNAVAILABLE
    call selectChannel
.usage:
    test byte [rsp+96],2
    jz .gpu
    mov [baseline],0
    mov dword [values+CPU_USAGE],STALE
.gpu:
    test byte [rsp+96],12
    jz .done
    mov [retryAt],0
    test byte [rsp+96],4
    jz .counters
    mov byte [thermalUnsupported],0
    call closeThermal
    mov dword [values+GPU_TEMP],UNAVAILABLE
.counters:
    test byte [rsp+96],8
    jz .done
    call closeCounters
    mov dword [values+GPU_USAGE],UNAVAILABLE
.done:
finish changeSources

; Reopen on topology/resume, or after a long gap. Failed providers
; retry independently so an unsupported sensor cannot starve the other.
frame resetSensors
    mov eax,(1 shl METRICS)-1
    call changeSources
    mov qword [selectedLuid],0
    mov qword [lastTick],0
    mov dword [values+GPU_USAGE],STALE
    mov dword [values+GPU_TEMP],STALE
finish resetSensors

frame sample
    call [GetTickCount64]
    mov [rsp+96],rax
    sub rax,[lastTick]
    mov ecx,[interval]
    ; A shorter timer does not make the preceding, longer cycle a stall.
    cmp ecx,[lastPeriod]
    cmovb ecx,[lastPeriod]
    imul ecx,4
    cmp rax,rcx
    jbe .current
    call resetSensors
.current:
    mov eax,[interval]
    mov [lastPeriod],eax
    mov rax,[rsp+96]
    mov [lastTick],rax
    call pollGsa
    cmp dword [enabled+CPU_USAGE],0
    je .gpu
    call sampleCpu
.gpu:
    mov eax,[enabled+GPU_TEMP]
    or eax,[enabled+GPU_USAGE]
    jz .done
    mov rax,[lastTick]
    cmp rax,[retryAt]
    jb .collect
    add rax,RETRY_MS
    mov [retryAt],rax
    ; If every enabled GPU source is missing, a driver reset may
    ; have invalidated the LUID even without WM_DISPLAYCHANGE.
    cmp dword [values+GPU_TEMP],0
    jge .thermal
    cmp dword [values+GPU_USAGE],0
    jge .thermal
    mov rax,[selectedLuid]
    mov [rsp+88],rax
    call selectAdapter
    mov rax,[rsp+88]
    cmp [selectedLuid],rax
    je .selected
    mov byte [thermalUnsupported],0
    call closeThermal
    call closeCounters
.selected:
    cmp qword [selectedLuid],0
    je .collect
.thermal:
    cmp dword [enabled+GPU_TEMP],0
    je .usage
    cmp dword [queryInfo],0
    jne .usage
    cmp byte [thermalUnsupported],0
    jne .usage
    call openThermal
.usage:
    cmp dword [enabled+GPU_USAGE],0
    je .collect
    cmp qword [pdhQuery],0
    jne .collect
    call openCounters
.collect:
    mov eax,UNAVAILABLE
    cmp dword [queryInfo],0
    je .saveTemp
    call readThermal
.saveTemp:
    mov [values+GPU_TEMP],eax
    mov eax,UNAVAILABLE
    cmp qword [pdhQuery],0
    je .saveUsage
    call readCounters
.saveUsage:
    mov [values+GPU_USAGE],eax
.done:
finish sample
