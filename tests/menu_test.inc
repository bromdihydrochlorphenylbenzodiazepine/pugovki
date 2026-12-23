    ; Message-only test HWND for the real, replaceable timer.
    xor ecx,ecx
    lea rdx,[staticClass]
    xor r8d,r8d
    xor r9d,r9d
    mov [rsp+32],rcx
    mov [rsp+40],rcx
    mov [rsp+48],rcx
    mov [rsp+56],rcx
    mov qword [rsp+64],-3
    mov [rsp+72],rcx
    mov [rsp+80],rcx
    mov [rsp+88],rcx
    call [CreateWindowExW]
    test rax,rax
    jz .render
    mov [window],rax
    call loadConfig
    call armTimer
    test rax,rax
    jz .render
    mov dword [values],37
    mov dword [values+4],0
    mov dword [values+8],99
    mov dword [values+12],100
    call showTray
    mov ecx,-10
    call [GetStdHandle]
    mov [rsp+96],rax
    mov ecx,-11
    call [GetStdHandle]
    mov [rsp+88],rax
.requestMenu:
    mov rcx,[rsp+96]
    lea rdx,[menuCommand]
    mov r8d,8
    lea r9,[rsp+72]
    mov qword [rsp+32],0
    call [ReadFile]
    test eax,eax
    jz .endMenu
    cmp dword [rsp+72],8
    jne .render
    cmp [menuCommand],-1
    jne .openMenu
    lea rcx,[msg]
    mov rdx,[window]
    mov r8d,WM_TIMER
    mov r9d,WM_TIMER
    call [GetMessageW]
    test eax,eax
    jle .render
    cmp qword [msg+16],1
    jne .render
    jmp .response
.openMenu:
    mov [mockCase],0
    mov [menuChecks],0
    mov edx,WM_TRAY
    mov r8d,[menuCommand+4]
    mov r9d,WM_RBUTTONUP
    xor ecx,ecx
    call windowProc
    ; A visual choice or reload redraws all enabled icons. A cancelled
    ; menu leaves the surface alone.
    mov eax,[menuCommand]
    cmp eax,64
    jb .visualCommand
    cmp eax,80
    jb .response
    jmp .noDraw
.visualCommand:
    test eax,eax
    jz .noDraw
    cmp eax,21
    je .noDraw
    mov eax,[enabled]
    add eax,[enabled+4]
    add eax,[enabled+8]
    add eax,[enabled+12]
    cmp eax,[mockCase]
    jne .render
    jmp .response
.noDraw:
    cmp [mockCase],0
    jne .render
.response:
    mov eax,[interval]
    mov [rsp+76],eax
    mov eax,dword [present]
    mov [rsp+80],eax
    mov eax,[menuChecks]
    mov [rsp+40],eax
    mov rax,qword [visual]
    mov [rsp+44],rax
    mov eax,[unitsMode]
    mov [rsp+52],eax
    movups xmm0,[shown]
    movups [rsp+56],xmm0
    mov eax,[gsaEpoch]
    mov [rsp+72],eax
    mov rcx,[rsp+88]
    lea rdx,[rsp+40]
    mov r8d,44
    lea r9,[rsp+84]
    mov qword [rsp+32],0
    call [WriteFile]
    test eax,eax
    jnz .requestMenu
    jmp .render
.endMenu:
    mov rcx,[window]
    call [DestroyWindow]
    call freeSurface
    xor ecx,ecx
    jmp .exit
