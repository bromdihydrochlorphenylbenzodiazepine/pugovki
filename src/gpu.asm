; dxgi.h, d3dkmthk.h and pdh.h, x64 only
EnumAdapters1 = 12*8
GetDesc1 = 10*8
Release = 2*8
DESC_VRAM = 272
DESC_LUID = 296
DESC_FLAGS = 304
REMOTE_OR_SOFTWARE = 3
KMTQAITYPE_DRIVERVERSION = 13
KMTQAITYPE_ADAPTERPERFDATA = 62
WDDM_2_4 = 2400
PERF_TEMP = 56
PERF_POWER = 60
PDH_NO_DATA = 800007D5h
PDH_CSTATUS_NO_INSTANCE = 800007D1h
PDH_FMT_DOUBLE = 200h
PDH_FMT_NOCAP100 = 8000h
PDH_ITEM = 24
PDH_BYTES = 2 shl 20
ENGINE_LIMIT = 256
RETRY_MS = 15000

; RCX = ASCII export in the already imported GDI32. Returns pointer or NULL.
frame resolveGdi
    mov [rsp+96],rcx
    lea rcx,[gdiName]
    call [GetModuleHandleW]
    test rax,rax
    jz .done
    mov rcx,rax
    mov rdx,[rsp+96]
    call [GetProcAddress]
.done:
finish resolveGdi

; Enumerate every physical DXGI adapter. Never substitute another adapter
; for an explicit DXGI index. COM objects stay local to enumeration.
frame selectAdapter
    mov qword [selectedLuid],0
    lea rcx,[factoryIID]
    lea rdx,[rsp+96]
    call [CreateDXGIFactory1]
    test eax,eax
    js .done
    mov dword [rsp+80],0
    mov qword [rsp+72],0
.next:
    mov rcx,[rsp+96]
    mov rax,[rcx]
    mov edx,[rsp+80]
    lea r8,[rsp+88]
    call qword [rax+EnumAdapters1]
    test eax,eax
    js .releaseFactory
    mov rcx,[rsp+88]
    mov rax,[rcx]
    lea rdx,[desc1]
    call qword [rax+GetDesc1]
    test eax,eax
    js .skip
    test dword [desc1+DESC_FLAGS],REMOTE_OR_SOFTWARE
    jnz .skip
    mov rdx,[desc1+DESC_LUID]
    test rdx,rdx
    jz .skip
    mov rax,[desc1+DESC_VRAM]
    mov ecx,[adapterIndex]
    cmp ecx,-1
    jne .manual
    cmp qword [selectedLuid],0
    je .select
    cmp rax,[rsp+72]
    jbe .skip
    jmp .select
.manual:
    cmp ecx,[rsp+80]
    jne .skip
.select:
    mov [selectedLuid],rdx
    mov [rsp+72],rax
.skip:
    mov rcx,[rsp+88]
    mov rax,[rcx]
    call qword [rax+Release]
    inc dword [rsp+80]
    jmp .next
.releaseFactory:
    mov rcx,[rsp+96]
    mov rax,[rcx]
    call qword [rax+Release]
.done:
finish selectAdapter

; Query driver version before using the WDDM 2.4 performance record.
frame openThermal
    lea rcx,[openName]
    call resolveGdi
    test rax,rax
    jz .done
    mov [rsp+96],rax
    lea rcx,[closeName]
    call resolveGdi
    test rax,rax
    jz .done
    mov [closeAdapter],rax
    lea rcx,[queryName]
    call resolveGdi
    test rax,rax
    jz .done
    mov [queryAdapter],rax
    mov rax,[selectedLuid]
    mov [rsp+64],rax
    mov dword [rsp+72],0
    lea rcx,[rsp+64]                 ; OPENADAPTERFROMLUID {LUID,handle}
    call qword [rsp+96]
    test eax,eax
    jnz .done
    mov eax,[rsp+72]
    test eax,eax
    jz .done
    mov [queryInfo],eax
    mov dword [queryInfo+4],KMTQAITYPE_DRIVERVERSION
    mov dword [rsp+80],0
    lea rax,[rsp+80]
    mov [queryInfo+8],rax
    mov dword [queryInfo+16],4
    lea rcx,[queryInfo]
    call [queryAdapter]
    test eax,eax
    jnz .close
    cmp dword [rsp+80],0
    je .close
    cmp dword [rsp+80],WDDM_2_4
    jb .unsupported
    call findPowerNode
    mov dword [queryInfo+4],KMTQAITYPE_ADAPTERPERFDATA
    lea rax,[perfData]
    mov [queryInfo+8],rax
    mov dword [queryInfo+16],64
    jmp .done
.unsupported:
    ; Cache only a known old driver until an adapter or source reset.
    mov byte [thermalUnsupported],1
.close:
    call closeThermal
.done:
finish openThermal

frame closeThermal
    cmp dword [queryInfo],0
    je .done
    lea rcx,[queryInfo]               ; CLOSEADAPTER contains only hAdapter
    call [closeAdapter]
    mov dword [queryInfo],0
    mov dword [powerNode],0
.done:
finish closeThermal

frame readThermal
    pxor xmm0,xmm0
    movups [perfData],xmm0            ; PhysicalAdapterIndex = 0
    movups [perfData+16],xmm0
    movups [perfData+32],xmm0
    movups [perfData+48],xmm0
    lea rcx,[queryInfo]
    call [queryAdapter]
    test eax,eax
    jnz .failed
    cmp byte [perfData+PERF_POWER],0
    jne .convert
    call checkD0
    test eax,eax
    jz .missing
.convert:
    call temperature
    jmp .done
.missing:
    mov eax,UNAVAILABLE
    jmp .done
.failed:
    call closeThermal
    mov eax,STALE
.done:
finish readThermal

; Treat zero (common missing driver telemetry) as ambiguous.
temperature:
    cmp byte [perfData+PERF_POWER],1
    ja .invalid
    mov eax,[perfData+PERF_TEMP]
    test eax,eax
    jz .invalid
    cmp eax,1500
    ja .invalid
    add eax,5
    xor edx,edx
    mov ecx,10
    div ecx
    ret
.invalid:
    mov eax,UNAVAILABLE
    ret

include 'power.asm'

frame closeCounters
    mov rcx,[pdhQuery]
    test rcx,rcx
    jz .done
    call [PdhCloseQuery]
    mov qword [pdhQuery],0
    mov qword [counter],0
.done:
    mov byte [primed],0
finish closeCounters

frame openCounters
    xor ecx,ecx
    xor edx,edx
    lea r8,[pdhQuery]
    call [PdhOpenQueryW]
    test eax,eax
    jnz .done
    mov rcx,[pdhQuery]
    lea rdx,[counterPath]
    xor r8d,r8d
    lea r9,[counter]
    call [PdhAddEnglishCounterW]
    test eax,eax
    jz .done
    call closeCounters
.done:
finish openCounters

frame readCounters
    mov rcx,[pdhQuery]
    call [PdhCollectQueryData]
    test eax,eax
    jnz .failed
    cmp byte [primed],0
    jne .read
    mov byte [primed],1
.missing:
    mov eax,UNAVAILABLE
    jmp .done
.read:
    mov dword [rsp+64],PDH_BYTES
    mov rcx,[counter]
    ; Validate each raw percentage before capping the per-engine sum.
    mov edx,PDH_FMT_DOUBLE or PDH_FMT_NOCAP100
    lea r8,[rsp+64]
    lea r9,[rsp+72]
    lea rax,[items]
    mov [rsp+32],rax
    call [PdhGetFormattedCounterArrayW]
    test eax,eax
    jnz .failed
    mov ecx,[rsp+72]
    cmp ecx,PDH_BYTES/PDH_ITEM
    ja .failed
    lea rdx,[items]
    call busiest
    jmp .done
.failed:
    ; A wildcard can have no instances between workloads. Keep the query.
    cmp eax,PDH_NO_DATA
    je .missing
    cmp eax,PDH_CSTATUS_NO_INSTANCE
    je .missing
    call closeCounters
    mov eax,STALE
.done:
finish readCounters

; RCX = count, RDX = PDH_FMT_COUNTERVALUE_ITEM_W array (name +0,
; CStatus +8, double +16). Return nearest integer %, or UNAVAILABLE.
frame busiest
    mov [rsp+96],rdx
    mov [rsp+88],ecx
    mov dword [rsp+80],UNAVAILABLE
    lea rax,[totals]
    pxor xmm0,xmm0
    mov ecx,ENGINE_LIMIT*8
.clear:
    sub ecx,16
    movups [rax+rcx],xmm0
    jnz .clear
.next:
    cmp dword [rsp+88],0
    je .result
    mov rdx,[rsp+96]
    cmp dword [rdx+8],1               ; VALID_DATA / NEW_DATA
    ja .skip
    mov rcx,[rdx]
    test rcx,rcx
    jz .skip
    call engineIndex
    cmp eax,ENGINE_LIMIT
    jae .skip
    mov rdx,[rsp+96]
    movsd xmm0,[rdx+16]
    xorpd xmm1,xmm1
    ucomisd xmm0,xmm1
    jb .skip                          ; also NaN
    ucomisd xmm0,[hundred]
    ja .skip
    lea rdx,[totals]
    addsd xmm0,[rdx+rax*8]
    movsd [rdx+rax*8],xmm0
    minsd xmm0,[hundred]
    addsd xmm0,[half]
    cvttsd2si ecx,xmm0
    cmp ecx,[rsp+80]
    jle .skip
    mov [rsp+80],ecx
.skip:
    add qword [rsp+96],PDH_ITEM
    dec dword [rsp+88]
    jmp .next
.result:
    mov eax,[rsp+80]
finish busiest

; Match a NUL-terminated provider instance. Consume one WCHAR at a time,
; rejecting unknown layouts instead of guessing a GPU from PID or order.
; RCX = name, EAX = engine number or -1. Volatile registers only.
; Compare an ASCII token with the WCHAR stream. Preserve LUID and engine.
macro literal token {
    local .token
    lea r11,[token]
  .token:
    movzx eax,byte [r11]
    cmp word [rcx],ax
    jne .bad
    add rcx,2
    inc r11
    cmp byte [r11],0
    jne .token
}
engineIndex:
    literal pidPrefix
    mov r11,rcx
.pid:
    movzx eax,word [rcx]
    sub eax,'0'
    cmp eax,9
    ja .suffix
    add rcx,2
    jmp .pid
.suffix:
    cmp rcx,r11
    je .bad
    literal luidPrefix
    xor r8d,r8d
    mov r9d,2
.part:
    cmp word [rcx],'0'
    jne .bad
    cmp word [rcx+2],'x'
    jne .bad
    add rcx,4
    xor r10d,r10d
    mov r11d,8
.hex:
    movzx eax,word [rcx]
    add rcx,2
    sub eax,'0'
    cmp eax,9
    jbe .digit
    or eax,20h
    sub eax,'a'-'0'
    cmp eax,5
    ja .bad
    add eax,10
.digit:
    shl r10d,4
    or r10d,eax
    dec r11d
    jnz .hex
    shl r8,32
    or r8,r10
    cmp word [rcx],'_'
    jne .bad
    add rcx,2
    dec r9d
    jnz .part
    cmp r8,[selectedLuid]
    jne .bad
    literal enginePrefix
    xor edx,edx
    mov r8,rcx
.number:
    movzx eax,word [rcx]
    sub eax,'0'
    cmp eax,9
    ja .end
    imul edx,edx,10
    add edx,eax
    cmp edx,ENGINE_LIMIT
    jae .bad
    add rcx,2
    jmp .number
.end:
    cmp rcx,r8
    je .bad
    literal typePrefix
    cmp word [rcx],0
    je .bad
    mov eax,edx
    ret
.bad:
    mov eax,-1
    ret

