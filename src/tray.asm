frame removeTray
    mov dword [rsp+96],0
.next:
    mov eax,[rsp+96]
    lea rdx,[present]
    ; DELETE is safe even if Explorer forgot an ID or a preceding
    ; MODIFY failed. Never leave a possibly live registration behind.
    mov byte [rdx+rax],0
    inc eax
    mov [nid+NID_ID],eax
    mov ecx,NIM_DELETE
    lea rdx,[nid]
    call [Shell_NotifyIconW]
    inc dword [rsp+96]
    cmp dword [rsp+96],METRICS
    jb .next
finish removeTray

frame showTray
    call measureIcon
    cmp [side],eax
    je .begin
    mov ecx,eax
    call surface
    test eax,eax
    jz .done
    call invalidateTray
.begin:
    mov dword [rsp+96],0
.next:
    mov ecx,[rsp+96]
    lea rdx,[enabled]
    cmp dword [rdx+rcx*4],0
    jne .visible
    lea rdx,[present]
    cmp byte [rdx+rcx],0
    je .skip
if MENU_TEST = 0
    inc ecx
    mov [nid+NID_ID],ecx
    mov ecx,NIM_DELETE
    lea rdx,[nid]
    call [Shell_NotifyIconW]
    test eax,eax
    jz .skip
    mov ecx,[rsp+96]
    lea rdx,[present]
end if
    mov byte [rdx+rcx],0
    jmp .skip
.visible:
    lea rdx,[values]
    mov eax,[rdx+rcx*4]
    lea rdx,[present]
    cmp byte [rdx+rcx],0
    je .render
    lea rdx,[shown]
    cmp eax,[rdx+rcx*4]
    je .skip
.render:
    mov [rsp+88],eax
    call raster
    lea rcx,[iconInfo]
    call [CreateIconIndirect]
    test rax,rax
    jz .skip
    mov [nid+NID_ICON],rax
    mov eax,[rsp+96]
    lea rdx,[present]
    movzx ecx,byte [rdx+rax]          ; absent ADD (0), present MODIFY (1)
    inc eax
    mov [nid+NID_ID],eax
if MENU_TEST
    inc [mockCase]
    mov eax,1
    test eax,eax
    jmp .record
end if
    mov [rsp+80],ecx
    lea rdx,[nid]
    call [Shell_NotifyIconW]
    test eax,eax
    jnz .record
    ; TaskbarCreated can also mean a primary DPI change. Some shells
    ; retain the old registrations. Try the complementary operation.
    mov ecx,[rsp+80]
    xor ecx,1
    lea rdx,[nid]
    call [Shell_NotifyIconW]
.record:
    mov ecx,[rsp+96]
    lea rdx,[present]
    test eax,eax
    setnz byte [rdx+rcx]
    jz .release
    lea rdx,[shown]
    mov eax,[rsp+88]
    mov [rdx+rcx*4],eax
.release:
    mov rcx,[nid+NID_ICON]
    call [DestroyIcon]
.skip:
    inc dword [rsp+96]
    cmp dword [rsp+96],METRICS
    jb .next
.done:
finish showTray

invalidateTray:
    mov eax,DIRTY
    movd xmm0,eax
    pshufd xmm0,xmm0,0
    movups [shown],xmm0
    ret

; RDX points at a UTF-16 label. Return the following label.
nextLabel:
    cmp word [rdx],0
    lea rdx,[rdx+2]
    jne nextLabel
    ret

; Resolve inherited glyphs without changing the saved selection.
menuGlyph:
    mov eax,[glyphStyle]
    cmp eax,5
    jb .done
    lea rdx,[metricStyles]
    mov eax,[rdx]
    test eax,eax
    cmovs eax,[globalStyle]
    mov ecx,3
.next:
    mov r8d,[rdx+rcx*4]
    test r8d,r8d
    cmovs r8d,[globalStyle]
    cmp eax,r8d
    jne .mixed
    dec ecx
    jnz .next
.done:
    ret
.mixed:
    mov eax,5
    ret

frame menu
    call [CreatePopupMenu]
    test rax,rax
    jz .done
    mov [rsp+96],rax
    lea rdx,[menuLabels]
    mov dword [rsp+80],0            ; group
.group:
    mov [rsp+72],rdx
    call [CreatePopupMenu]
    test rax,rax
    jz .cancel
    mov [rsp+88],rax
    mov r8,rax
    mov rcx,[rsp+96]
    mov edx,10h                     ; MF_POPUP
    mov r9,[rsp+72]
    call [AppendMenuW]
    test eax,eax
    jnz .attached
    mov rcx,[rsp+88]
    call [DestroyMenu]
    jmp .cancel
.attached:
    ; DestroyMenu(root) now owns this submenu on every exit path.
    mov eax,[rsp+80]
    test eax,eax
    jnz .notIcons
    call enabledMask
    jmp .active
.notIcons:
    cmp eax,1
    jne .appearance
    call menuGlyph
    jmp .active
.appearance:
    lea rdx,[visual]
    mov eax,[rdx+rax*4-4]
    test eax,eax
    jns .active
    mov eax,[showUnits]
    xor eax,1
    add eax,eax                     ; legacy off -> Never
.active:
    mov [rsp+60],eax
    mov dword [rsp+56],0
    mov rdx,[rsp+72]
.item:
    call nextLabel
    mov [rsp+72],rdx
    cmp word [rdx],0
    je .next
    mov r9,rdx
    mov ecx,[rsp+80]
    lea rdx,[menuBases]
    movzx r8d,byte [rdx+rcx]
    mov eax,[rsp+56]
    add r8d,eax
    xor edx,edx
    test ecx,ecx
    jnz .single
    bt [rsp+60],eax
    jnc .append
    mov edx,8                        ; MF_CHECKED
    mov eax,[rsp+60]
    lea ecx,[rax-1]
    test ecx,eax
    jnz .append
    inc edx                          ; MF_GRAYED on the sole visible icon
    jmp .append
.single:
    cmp ecx,1
    ja .check
    cmp eax,5
    jne .check
    cmp eax,[rsp+60]
    jne .advance
    mov edx,9                        ; checked, informational only
    jmp .append
.check:
    cmp eax,[rsp+60]
    sete dl
    shl edx,3
.append:
    mov rcx,[rsp+88]
    call [AppendMenuW]
    test eax,eax
    jz .cancel
.advance:
    inc dword [rsp+56]
    mov rdx,[rsp+72]
    jmp .item
.next:
    add rdx,2
    inc dword [rsp+80]
    cmp dword [rsp+80],4
    jb .group
    mov rcx,[rsp+96]
    mov edx,800h
    xor r8d,r8d
    xor r9d,r9d
    call [AppendMenuW]
    test eax,eax
    jz .cancel
    mov rcx,[rsp+96]
    xor edx,edx
    mov r8d,1
    lea r9,[reloadText]
    call [AppendMenuW]
    test eax,eax
    jz .cancel
    mov rcx,[rsp+96]
    mov edx,800h
    xor r8d,r8d
    xor r9d,r9d
    call [AppendMenuW]
    test eax,eax
    jz .cancel
    mov rcx,[rsp+96]
    xor edx,edx
    mov r8d,2
    lea r9,[exitText]
    call [AppendMenuW]
    test eax,eax
    jz .cancel
if MENU_TEST
    match =1, MENUTEST { include '../tests/menu_state.inc' }
else
    lea rcx,[rsp+64]
    call [GetCursorPos]
    test eax,eax
    jz .cancel
    mov rcx,[window]
    call [SetForegroundWindow]
    mov rcx,[rsp+96]
    mov edx,102h                  ; TPM_RETURNCMD | TPM_RIGHTBUTTON
    mov r8d,[rsp+64]
    mov r9d,[rsp+68]
    mov qword [rsp+32],0
    mov rax,[window]
    mov [rsp+40],rax
    mov qword [rsp+48],0
    call [TrackPopupMenu]
end if
    jmp .cleanup
.cancel:
    xor eax,eax
.cleanup:
    mov [rsp+64],eax
    mov rcx,[rsp+96]
    call [DestroyMenu]
if MENU_TEST = 0
    mov rcx,[window]
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call [PostMessageW]
end if
    cmp byte [closing],0
    jne .done
    mov eax,[rsp+64]
    cmp eax,16
    jb .standard
    cmp eax,64
    jb .appearanceCommand
    sub eax,64
    cmp eax,4
    jae .done
    mov [rsp+56],eax
    call enabledMask
    mov ecx,[rsp+56]
    btc eax,ecx
    test eax,eax
    jz .done
    mov [busy],1
    lea rdx,[enabled]
    xor dword [rdx+rcx*4],1
    mov eax,1
    shl eax,cl
    call changeSources
    call showTray
    ; A file with four explicit zeros was recovered to all-on at load.
    ; Saving only another zero would undo this toggle on the next launch.
    cmp [recoveredIcons],0
    je .oneIcon
    mov [recoveredIcons],0
    mov dword [rsp+56],3
.repair:
    mov ecx,[rsp+56]
    call saveSetting
    inc dword [rsp+56]
    cmp dword [rsp+56],7
    jb .repair
    jmp .release
.oneIcon:
    mov ecx,[rsp+56]
    add ecx,3
    jmp .save
.appearanceCommand:
    cmp eax,21
    je .done
    mov ecx,eax
    shr ecx,4
    dec ecx
    and eax,15
    lea rdx,[visual]
    mov [rdx+rcx*4],eax
    mov [rsp+56],ecx
    mov byte [busy],1
    call invalidateTray
    call showTray
    mov ecx,[rsp+56]
.save:
    call saveSetting
.release:
    mov byte [busy],0
    cmp byte [closePending],0
    jne .close
    jmp .done
.standard:
    cmp dword [rsp+64],1
    jne .exit
    call reload
    jmp .done
.exit:
    cmp dword [rsp+64],2
    jne .done
.close:
    mov rcx,[window]
    call [DestroyWindow]
.done:
finish menu
