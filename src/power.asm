; On unlinked GPUs some drivers return zero for the linked-adapter
; override even during active rendering. Identify the physical PnP node
; once, then require last reported D0 plus nonzero live telemetry.
; The PnP snapshot alone cannot establish the current power state.
KMTQAITYPE_PHYSICALADAPTERCOUNT = 30
KMTQAITYPE_PHYSICALADAPTERPNPKEY = 41
CM_DRP_DEVICE_POWER_DATA = 1Fh
PowerDeviceD0 = 1

frame findPowerNode
    mov dword [powerNode],0
    mov dword [queryInfo+4],KMTQAITYPE_PHYSICALADAPTERCOUNT
    mov dword [queryInfo+16],4
    mov dword [rsp+80],0
    lea rax,[rsp+80]
    mov [queryInfo+8],rax
    lea rcx,[queryInfo]
    call [queryAdapter]
    test eax,eax
    jnz .done
    cmp dword [rsp+80],1
    jne .done
    mov dword [queryInfo+4],KMTQAITYPE_PHYSICALADAPTERPNPKEY
    lea rax,[rsp+48]
    mov [queryInfo+8],rax
    mov dword [queryInfo+16],24
    mov dword [rsp+48],0
    mov dword [rsp+52],1              ; D3DKMT_PNP_KEY_HARDWARE
    lea rax,[pnpPath]
    mov word [rax],0
    mov [rsp+56],rax
    lea rax,[rsp+80]
    mov [rsp+64],rax
    mov dword [rsp+80],512
    lea rcx,[queryInfo]
    call [queryAdapter]
    test eax,eax
    jnz .done
    ; Accept only ...\Enum\<device instance ID>\Device Parameters.
    ; Unknown registry layouts disable the fallback. No key is opened.
    lea rax,[pnpPath]
    xor edx,edx
.scan:
    cmp word [rax],0
    je .end
    cmp word [rax],'\'
    jne .next
    mov rdx,rax
.next:
    add rax,2
    jmp .scan
.end:
    test rdx,rdx
    jz .done
    mov [rsp+96],rdx
    lea rcx,[rdx+2]
    lea rdx,[parameters]
    call [lstrcmpiW]
    test eax,eax
    jnz .done
    mov rax,[rsp+96]
    mov word [rax],0
    lea rdx,[pnpPath]
    sub rax,12
.search:
    cmp rdx,rax
    ja .done
    mov r8,006D0075006E0065h          ; UTF-16 enum
    mov r9,0020002000200020h
    cmp word [rdx],'\'
    jne .advance
    mov r10,[rdx+2]
    or r10,r9
    cmp r10,r8
    jne .advance
    cmp word [rdx+10],'\'
    je .locate
.advance:
    add rdx,2
    jmp .search
.locate:
    add rdx,12
    cmp word [rdx],0
    je .done
    lea rcx,[rsp+80]
    xor r8d,r8d
    call [CM_Locate_DevNodeW]
    test eax,eax
    jnz .done
    mov eax,[rsp+80]
    mov [powerNode],eax
.done:
finish findPowerNode

frame checkD0
    xor eax,eax
    mov ecx,[powerNode]
    test ecx,ecx
    jz .done
    cmp dword [perfData+52],0         ; power in tenths of a percent
    je .done
    cmp qword [perfData+8],0          ; current memory frequency
    je .done
    mov edx,CM_DRP_DEVICE_POWER_DATA
    xor r8d,r8d
    lea r9,[powerData]
    mov dword [rsp+64],56             ; CM_POWER_DATA
    lea rax,[rsp+64]
    mov [rsp+32],rax
    mov qword [rsp+40],0
    call [CM_Get_DevNode_Registry_PropertyW]
    test eax,eax
    jnz .bad
    cmp dword [rsp+64],56
    jne .bad
    cmp dword [powerData],56
    jne .bad
    cmp dword [powerData+4],PowerDeviceD0
    sete al
    jmp .done
.bad:
    xor eax,eax
.done:
finish checkD0
