stackedTop = mockCase+4
; Only in TEST+PREVIEW. One request = side, metric, value, light.
; Negative side reloads pugovki.ini in this same process.
    mov ecx,-10
    call [GetStdHandle]
    mov [rsp+96],rax
    mov ecx,-11
    call [GetStdHandle]
    mov [rsp+88],rax
    call loadConfig
.request:
    mov rcx,[rsp+96]
    lea rdx,[rsp+48]
    mov r8d,16
    lea r9,[rsp+72]
    mov qword [rsp+32],0
    call [ReadFile]
    test eax,eax
    jz .endPreview
    cmp dword [rsp+72],16
    jne .render
    cmp dword [rsp+48],0
    jge .positive
    neg dword [rsp+48]
    call loadConfig
.positive:
    mov ecx,[rsp+48]
    cmp ecx,16
    jb .render
    cmp ecx,MAX_ICON
    ja .render
    call surface
    test eax,eax
    jz .render
    mov eax,[rsp+60]
    cmp eax,1
    ja .render
    mov [light],eax
    mov ecx,[rsp+52]
    cmp ecx,METRICS
    jae .render
    mov eax,[rsp+56]
    cmp eax,999
    jg .render
    lea rdx,[values]
    mov [rdx+rcx*4],eax
    mov [mockCase],0
    call raster
    ; A hidden icon unit must still appear in the tooltip.
    lea rax,[nid+NID_TIP]
.tipEnd:
    cmp word [rax],10                 ; units end the first line before WMI details
    je .suffix
    cmp word [rax],0
    je .suffix
    add rax,2
    jmp .tipEnd
.suffix:
    test dword [rsp+52],1
    jnz .percentTip
    cmp dword [rax-4],004300B0h
    jne .render
    jmp .checkedTip
.percentTip:
    cmp word [rax-2],'%'
    jne .render
.checkedTip:
    cmp [mockCase],-1
    je .render
    lea rcx,[iconInfo]
    call [CreateIconIndirect]
    test rax,rax
    jz .render
    mov rcx,rax
    call [DestroyIcon]
    test eax,eax
    jz .render
    mov rcx,[rsp+88]
    mov rdx,[pixels]
    mov r8d,[side]
    imul r8d,r8d
    shl r8d,2
    lea r9,[rsp+72]
    mov qword [rsp+32],0
    call [WriteFile]
    test eax,eax
    jnz .request
    jmp .render
.endPreview:
    call freeSurface
    xor ecx,ecx
    jmp .exit
