; One UI producer, one MTA consumer. Aligned x86 loads acquire the slot,
; XCHG publishes it. 0 = free, 1 = worker owns it, 2 = reply ready.
; No COM pointer crosses apartments. Only shutdown waits (after WM_QUIT).
frame stopGsa
    cmp [gsaHandle],0
    je .done
    mov [gsaQuit],1
    mov rcx,[gsaWake]
    call [SetEvent]
    mov rcx,[gsaHandle]
    mov edx,500
    call [WaitForSingleObject]
    test eax,eax
    jnz .done                 ; blocked provider: leave resources until ExitProcess
    mov rcx,[gsaHandle]
    call [CloseHandle]
    mov rcx,[gsaWake]
    call [CloseHandle]
    mov [gsaHandle],0
    mov [gsaWake],0
.done:
finish stopGsa

GSA_MIN_MS = 1000

; Expire after four source periods even on a faster UI timer.
gsaMaxAge:
    mov ecx,GSA_MIN_MS
    cmp ecx,[interval]
    cmovb ecx,[interval]
    shl ecx,2
    ret

frame collectGsa
    cmp [gsaState],2
    jne .done
    mov eax,[jobEpoch]
    cmp eax,[gsaEpoch]
    jne .free
    mov eax,[jobRole]
    cmp eax,[sensorRole]
    jne .free
    call [GetTickCount64]
    cmp [jobResult],0
    jl .failed
    sub rax,[jobTick]
    call gsaMaxAge
    cmp rax,rcx
    ja .timeout
    mov [failCount],0
    mov rax,[jobTick]
    mov [gsaStamp],rax
    mov eax,[jobResult]
    mov [values+CPU_TEMP],eax
    jmp .free
.timeout:
    call [GetTickCount64]
.failed:
    inc [failCount]
    add rax,15000
    mov [gsaRetry],rax
.expired:
    cmp [gsaStamp],0
    je .free
    mov dword [values+CPU_TEMP],STALE
.free:
    mov [gsaState],0
.done:
finish collectGsa

frame pollGsa
    call collectGsa
    cmp [channel],-1
    je .done
    cmp [failCount],3
    jae .done
    cmp dword [enabled+CPU_TEMP],0
    je .done
    mov rax,[lastTick]
    cmp [gsaStamp],0
    je .slot
    sub rax,[gsaStamp]
    call gsaMaxAge
    cmp rax,rcx
    jbe .slot
    mov dword [values+CPU_TEMP],STALE
.slot:
    cmp [gsaState],0
    jne .done
    mov rax,[lastTick]
    ; The worker publishes the actual method deadline before freeing the slot.
    ; Keep it across toggles, provider resets and interval changes.
    cmp rax,[gsaNext]
    jb .done
    cmp rax,[gsaRetry]
    jb .done
    cmp [gsaHandle],0
    jne .submit
    xor ecx,ecx
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call [CreateEventW]
    test rax,rax
    jz .retry
    mov [gsaWake],rax
    xor ecx,ecx
    xor edx,edx
    lea r8,[gsaThread]
    xor r9d,r9d
    mov [rsp+32],rcx
    mov [rsp+40],rcx
    call [CreateThread]
    test rax,rax
    jnz .started
    mov rcx,[gsaWake]
    call [CloseHandle]
    mov [gsaWake],0
    jmp .retry
.started:
    mov [gsaHandle],rax
.submit:
    mov eax,[gsaEpoch]
    mov [jobEpoch],eax
    mov eax,[sensorRole]
    mov [jobRole],eax
    mov eax,[channel]
    mov [jobIndex],eax
    mov rax,[lastTick]
    mov [jobTick],rax
    mov eax,1
    xchg eax,[gsaState]
    mov rcx,[gsaWake]
    call [SetEvent]
    test eax,eax
    jnz .done
    mov [gsaState],0
.retry:
    inc [failCount]
    mov rax,[lastTick]
    add rax,15000
    mov [gsaRetry],rax
.done:
finish pollGsa

frame gsaThread
    mov dword [rsp+96],0
.wait:
    mov rcx,[gsaWake]
    mov edx,-1
    cmp [services],0
    je .sleep
    mov edx,15000
.sleep:
    call [WaitForSingleObject]
    cmp [gsaQuit],0
    jne .exit
    cmp eax,102h
    je .idle
    test eax,eax
    jnz .exit
    mov [jobResult],UNAVAILABLE
    cmp dword [rsp+96],0
    jne .ready
    xor ecx,ecx
    xor edx,edx
    call [CoInitializeEx]
    recordResult
    test eax,eax
    js .publish
    mov dword [rsp+96],1
.ready:
    cmp [services],0
    je .connect
    mov eax,[jobEpoch]
    cmp eax,[connectedEpoch]
    je .read
    call disconnectGsa
.connect:
    mov eax,[jobEpoch]
    mov [connectedEpoch],eax
    call connectGsa
    test eax,eax
    jz .bad
.read:
    mov eax,[jobEpoch]
    cmp eax,[gsaEpoch]
    jne .publish
    cmp [gsaQuit],0
    jne .exit
    call readGsa
    mov [jobResult],eax
    test eax,eax
    js .bad
.publish:
    mov eax,2
    xchg eax,[gsaState]
    mov rcx,[window]
    mov edx,WM_GSA
    xor r8d,r8d
    xor r9d,r9d
    call [PostMessageW]
    jmp .wait
.bad:
    call disconnectGsa
    jmp .publish
.idle:
    call disconnectGsa
    jmp .wait
.exit:
    cmp dword [rsp+96],0
    je .done
    call disconnectGsa
    call [CoUninitialize]
.done:
    xor eax,eax
finish gsaThread

; WbemCli.h vtable ordinals, including IUnknown. Check HRESULT and
; required out pointers even when a provider returns a success status.
macro wcall object,slot {
    mov rcx,[object]
    mov rax,[rcx]
    call qword [rax+8*slot]
    recordResult
    test eax,eax
    js .fail
}
macro releaseGsa object {
    local .skip
    xor ecx,ecx
    xchg rcx,[object]
    test rcx,rcx
    jz .skip
    mov rax,[rcx]
    call qword [rax+16]
  .skip:
}

frame disconnectGsa
    lea rcx,[pathVariant]
    call [VariantClear]
    lea rax,[gsaObjectsEnd]
.next:
    sub rax,8
    mov [rsp+96],rax
    releaseGsa rax
    mov rax,[rsp+96]
    lea rdx,[gsaObjects]
    cmp rax,rdx
    ja .next
    mov rcx,[methodBstr]
    mov [methodBstr],0
    call [SysFreeString]
finish disconnectGsa

include 'schema.asm'

checkMethodId:
    cmp word [dataVariant],3           ; VT_I4
    jne .done
    cmp dword [dataVariant+8],293
.done:
    ret

frame connectGsa
    lea rcx,[gsaNamespace]
    call [SysAllocString]
    mov [namespaceBstr],rax
    test rax,rax
    jz .fail
    lea rcx,[gsaClass]
    call [SysAllocString]
    mov [classBstr],rax
    test rax,rax
    jz .fail
    lea rcx,[gsaMethod]
    call [SysAllocString]
    mov [methodBstr],rax
    test rax,rax
    jz .fail
    lea rcx,[locatorClass]
    xor edx,edx
    mov r8d,1
    lea r9,[locatorIID]
    lea rax,[locator]
    mov [rsp+32],rax
    call [CoCreateInstance]
    recordResult
    test eax,eax
    js .fail
    cmp [locator],0
    je .fail
    mov rdx,[namespaceBstr]
    xor r8d,r8d
    xor r9d,r9d
    mov [rsp+32],r8
    mov qword [rsp+40],80h             ; WBEM_FLAG_CONNECT_USE_MAX_WAIT
    mov [rsp+48],r8
    mov [rsp+56],r8
    lea rax,[services]
    mov [rsp+64],rax
    wcall locator,3                    ; ConnectServer
    mov rcx,[services]
    test rcx,rcx
    jz .fail
    mov edx,10                         ; WINNT, current identity
    xor r8d,r8d
    xor r9d,r9d
    mov qword [rsp+32],3               ; CALL
    mov qword [rsp+40],3               ; IMPERSONATE
    mov [rsp+48],r8
    mov [rsp+56],r8
    call [CoSetProxyBlanket]
    recordResult
    test eax,eax
    js .fail
    mov rdx,[classBstr]
    xor r8d,r8d
    xor r9d,r9d
    lea rax,[classObject]
    mov [rsp+32],rax
    mov [rsp+40],r8
    wcall services,6                   ; GetObject
    cmp [classObject],0
    je .fail
    lea rdx,[qualifiers]
    wcall classObject,3
    cmp [qualifiers],0
    je .fail
    lea rdx,[guidKey]
    xor r8d,r8d
    lea r9,[dataVariant]
    mov [rsp+32],r8
    wcall qualifiers,3
    jnz .fail
    cmp word [dataVariant],8
    jne .fail
    mov rcx,[dataVariant+8]
    test rcx,rcx
    jz .fail
    lea rdx,[gigabyteGuid]
    call matchGuid
    test eax,eax
    jz .fail
    lea rcx,[dataVariant]
    call [VariantClear]
    releaseGsa qualifiers
    call checkSchema
    test eax,eax
    jz .fail
    xor edx,edx
    lea r8,[inputObject]
    wcall signature,15                 ; SpawnInstance
    cmp [inputObject],0
    je .fail
    mov rdx,[classBstr]
    mov r8d,30h
    xor r9d,r9d
    lea rax,[enumerator]
    mov [rsp+32],rax
    wcall services,18                  ; CreateInstanceEnum
    cmp [enumerator],0
    je .fail
    mov edx,2000
    mov r8d,1
    lea r9,[gsaInstance]
    lea rax,[rsp+80]
    mov [rsp+32],rax
    mov dword [rsp+80],0
    wcall enumerator,4                 ; Next
    jnz .fail
    cmp dword [rsp+80],1
    jne .fail
    cmp [gsaInstance],0
    je .fail
    lea rdx,[gsaPath]
    xor r8d,r8d
    lea r9,[pathVariant]
    mov [rsp+32],r8
    mov [rsp+40],r8
    wcall gsaInstance,4                ; Get __RELPATH (local BSTR)
    cmp word [pathVariant],8
    jne .fail
    cmp qword [pathVariant+8],0
    je .fail
    mov eax,1
    jmp .cleanup
.fail:
    xor eax,eax
.cleanup:
    mov [rsp+96],eax
    lea rcx,[dataVariant]
    call [VariantClear]
    ; Keep only services and inputObject for subsequent polls.
    lea rax,[qualifiers]
.release:
    mov [rsp+88],rax
    releaseGsa rax
    mov rax,[rsp+88]
    lea rdx,[locator]
    sub rax,8
    cmp rax,rdx
    jae .release
    mov rcx,[classBstr]
    mov [classBstr],0
    call [SysFreeString]
    mov rcx,[namespaceBstr]
    mov [namespaceBstr],0
    call [SysFreeString]
    mov eax,[rsp+96]
finish connectGsa

; Signed degrees. This board CPU input cannot safely represent subzero
; readings in the UI. Zero and 127 also have no verified measurement.
decodeGsa:
    movsx eax,al
    cmp eax,1
    jl .invalid
    cmp eax,127
    jl .done
.invalid:
    mov eax,UNAVAILABLE
.done:
    ret

frame readGsa
    mov eax,[jobIndex]
    cmp eax,5
    ja .fail
    mov qword [dataVariant],17         ; VT_UI1
    mov [dataVariant+8],rax
    lea rdx,[gsaId]
    xor r8d,r8d
    lea r9,[dataVariant]
    mov [rsp+32],r8
    wcall inputObject,5                ; Put id
    mov word [dataVariant],0
    call [GetTickCount64]
    add rax,GSA_MIN_MS
    mov [gsaNext],rax
    mov rdx,[pathVariant+8]
    mov r8,[methodBstr]
    xor r9d,r9d
    mov [rsp+32],r9
    mov rax,[inputObject]
    mov [rsp+40],rax
    lea rax,[outputObject]
    mov [rsp+48],rax
    mov [rsp+56],r9
    wcall services,24                  ; ExecMethod: only ZFCGetCurrentTemp
    jnz .fail                          ; synchronous result must be WBEM_S_NO_ERROR
    cmp [outputObject],0
    je .fail
    lea rdx,[gsaReturn]
    xor r8d,r8d
    lea r9,[dataVariant]
    lea rax,[rsp+80]
    mov [rsp+32],rax
    mov [rsp+40],r8
    mov dword [rsp+80],0
    ; F30 exposes value but omits ReturnValue on the live instance.
    ; Only WBEM_E_NOT_FOUND on this optional property permits the fallback.
    mov rcx,[outputObject]
    mov rax,[rcx]
    call qword [rax+4*8]               ; IWbemClassObject::Get
    recordResult
    cmp eax,80041002h
    je .value
    test eax,eax
    jnz .fail
    cmp dword [rsp+80],11              ; CIM_BOOLEAN
    jne .fail
    cmp word [dataVariant],11          ; VT_BOOL
    jne .fail
    cmp word [dataVariant+8],-1
    jne .fail
    mov word [dataVariant],0           ; VT_BOOL owns no resources
.value:
    ; On WBEM_E_NOT_FOUND, Get left the input VT_EMPTY unchanged.
    lea rdx,[gsaValue]
    xor r8d,r8d
    lea r9,[dataVariant]
    mov dword [rsp+80],0
    lea rax,[rsp+80]                   ; CIMTYPE is LONG
    mov [rsp+32],rax
    mov [rsp+40],r8
    wcall outputObject,4
    jnz .fail
    cmp dword [rsp+80],17              ; CIM_UINT8, scalar
    jne .fail
    cmp word [dataVariant],17
    jne .fail
    mov al,byte [dataVariant+8]
    call decodeGsa
    jmp .cleanup
.fail:
    mov eax,UNAVAILABLE
.cleanup:
    mov [rsp+96],eax
    lea rcx,[dataVariant]
    call [VariantClear]
    releaseGsa outputObject
    mov eax,[rsp+96]
finish readGsa
