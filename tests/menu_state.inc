; Inspect all actual HMENU commands before simulating TrackPopupMenu.
    mov [menuChecks],0
    mov dword [rsp+56],0
.inspect:
    mov eax,[rsp+56]
    lea rdx,[.commands]
    movzx edx,byte [rdx+rax]
    mov rcx,[rsp+96]
    xor r8d,r8d
    call [GetMenuState]
    cmp eax,-1
    jne .exists
    cmp dword [rsp+56],5
    je .unchecked
    jmp .cancel
.exists:
    mov ecx,[rsp+56]
    cmp ecx,16
    jb .optional
    cmp ecx,20
    jae .optional
    mov [rsp+60],eax
    call enabledMask
    lea edx,[rax-1]
    test eax,edx
    mov eax,[rsp+60]
    jnz .enabled
    test eax,8
    jz .enabled
    test eax,1
    jz .cancel
    jmp .checked
.enabled:
    test eax,1
    jnz .cancel
    jmp .checked
.optional:
    cmp ecx,5
    jne .checked
    and eax,9
    cmp eax,9
    jne .cancel
.checked:
    test eax,8
    jz .unchecked
    mov ecx,[rsp+56]
    bts [menuChecks],ecx
.unchecked:
    inc dword [rsp+56]
    cmp dword [rsp+56],20
    jb .inspect
    ; No interval commands should remain in the menu.
    mov dword [rsp+56],80
.absent:
    mov rcx,[rsp+96]
    mov edx,[rsp+56]
    xor r8d,r8d
    call [GetMenuState]
    cmp eax,-1
    jne .cancel
    inc dword [rsp+56]
    cmp dword [rsp+56],86
    jb .absent
    mov eax,[menuCommand]
    cmp eax,1
    jbe .valid
    lea rdx,[.commands]
    mov ecx,20
.validate:
    dec ecx
    js .cancel
    cmp al,[rdx+rcx]
    jne .validate
    movzx eax,al
.valid:
    jmp .cleanup
.commands db 16,17,18,19,20,21,32,33,34,35,36,37,38,48,49,50,64,65,66,67
