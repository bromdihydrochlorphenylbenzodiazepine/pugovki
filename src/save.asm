; RAX = string list, ECX = zero-based ordinal.
nthName:
    test ecx,ecx
    jz .done
.skip:
    cmp byte [rax],0
    lea rax,[rax+1]
    jne .skip
    dec ecx
    jnz .skip
.done:
    ret

; Copy an ASCIIZ without its terminator to R10.
appendName:
    mov al,[rdx]
    test al,al
    jz .done
    mov [r10],al
    inc r10
    inc rdx
    jmp appendName
.done:
    ret

; ECX = changed group. Patch only the selected setting and its aliases.
; The extra 64 bytes cover a section, a key, a value and line breaks.
frame saveSetting
    cmp word [iniPath],0
    je .done
    ; 0..2 appearance, 3..6 visibility.
    mov [editSection],2
    cmp ecx,3
    jb .visual
    sub ecx,3
    mov edx,ecx
    lea rax,[enabled]
    mov ecx,[rax+rcx*4]
    lea rax,[boolNames]
    call nthName
    mov [editValue],rax
    lea ecx,[rdx+2]
    lea rax,[keys]
    call nthName
    mov [editKey],rax
    jmp .read
.visual:
    mov [rsp+96],ecx
    lea rax,[presetKey]
    cmp ecx,1
    jne .display
    mov [editSection],3
    jmp .selected
.display:
    lea rax,[visualKeys]
    call nthName
.selected:
    mov [editKey],rax
    mov ecx,[rsp+96]
    lea rax,[visualLists]
    mov rax,[rax+rcx*8]
    lea rdx,[visual]
    mov ecx,[rdx+rcx*4]
    call nthName
    mov [editValue],rax
.read:
    call readIni
    cmp eax,-2
    je .done
    mov [rsp+92],eax
    test eax,eax
    jns .size
    xor eax,eax
.size:
    mov [rsp+88],eax
    mov [editStart],0
    mov [sectionEnd],0
    lea r8,[iniBuffer]
    lea r9,[original]
    xor ecx,ecx
    mov [saveCRLF],1             ; default CRLF
.copy:
    cmp ecx,eax
    je .index
    mov dl,[r8+rcx]
    mov [r9+rcx],dl
    cmp dl,10
    jne .step
    mov [saveCRLF],0
    test ecx,ecx
    jz .step
    cmp byte [r8+rcx-1],13
    sete [saveCRLF]
.step:
    inc ecx
    jmp .copy
.index:
    mov byte [r9+rcx],0
    lea rdx,[skipBytes]
    xor eax,eax
.clear:
    mov qword [rdx+rax],0
    add eax,8
    cmp eax,INI_CAP/8
    jb .clear
    call parseIni
    mov rax,[editStart]
    cmp rax,-1
    je .done
    lea r8,[iniBuffer]
    test rax,rax
    jnz .offset
    mov rax,[sectionEnd]
    test rax,rax
    jg .offset
    mov eax,[rsp+88]
    jmp .prefix
.offset:
    sub rax,r8
.prefix:
    lea r9,[original]
    lea r10,[patched]
    lea r11,[skipBytes]
    xor ecx,ecx
.head:
    cmp ecx,eax
    je .change
    bt [r11],ecx
    jc .headNext
    mov dl,[r9+rcx]
    mov [r10],dl
    inc r10
.headNext:
    inc ecx
    jmp .head
.change:
    cmp [editStart],0
    je .insert
    mov rcx,[editEnd]
    sub rcx,r8
    jmp .value
.insert:
    lea rdx,[patched]
    cmp r10,rdx
    jz .section
    cmp byte [r10-1],10
    je .section
    call appendEol
.section:
    cmp [sectionEnd],0
    jne .key
    lea rdx,[displayHeader]
    cmp [editSection],3
    jne .header
    lea rdx,[colorsHeader]
.header:
    call appendName
    call appendEol
.key:
    mov rdx,[editKey]
    call appendName
    mov byte [r10],'='
    inc r10
.value:
    mov rdx,[editValue]
    call appendName
    cmp [editStart],0
    jne .tail
    call appendEol
.tail:
    cmp ecx,[rsp+88]
    je .length
    bt [r11],ecx
    jc .tailNext
    mov dl,[r9+rcx]
    mov [r10],dl
    inc r10
.tailNext:
    inc ecx
    jmp .tail
.length:
    lea rax,[patched]
    sub r10,rax
    cmp r10d,INI_CAP
    ja .done
    mov [rsp+80],r10d
    cmp r10d,[rsp+88]
    jne .create
    lea rdx,[original]
.unchanged:
    dec r10d
    mov cl,[rdx+r10]
    cmp cl,[rax+r10]
    jne .create
    test r10d,r10d
    jnz .unchanged
    jmp .done
.create:
    ; pugovki.tmp and pugovki.ini have the same length.
    lea rax,[iniPath]
    lea rdx,[tempPath]
    xor ecx,ecx
.path:
    mov r8w,[rax+rcx*2]
    mov [rdx+rcx*2],r8w
    inc ecx
    test r8w,r8w
    jnz .path
    sub ecx,INI_NAME_LEN
    lea rax,[tempName]
    xor r8d,r8d
.name:
    mov r9w,[rax+r8*2]
    mov [rdx+rcx*2],r9w
    inc ecx
    inc r8d
    test r9w,r9w
    jnz .name
    mov rcx,rdx
    mov edx,40000000h               ; GENERIC_WRITE
    xor r8d,r8d
    xor r9d,r9d
    mov qword [rsp+32],1            ; CREATE_NEW, never overwrite a foreign file
    mov qword [rsp+40],80h
    mov qword [rsp+48],0
    call [CreateFileW]
    cmp rax,-1
    je .done
    mov [rsp+64],rax
    mov rcx,rax
    lea rdx,[patched]
    mov r8d,[rsp+80]
    lea r9,[rsp+72]
    mov qword [rsp+32],0
    call [WriteFile]
    test eax,eax
    jz .failed
    mov eax,[rsp+72]
    cmp eax,[rsp+80]
    jne .failed
    mov rcx,[rsp+64]
    call [FlushFileBuffers]
    test eax,eax
    jz .failed
    mov rcx,[rsp+64]
    call [CloseHandle]
    test eax,eax
    jz .discard
    ; Abort if the source changed while writing the temporary file.
    call readIni
    cmp eax,[rsp+92]
    jne .discard
    mov r8d,8                       ; MOVEFILE_WRITE_THROUGH
    test eax,eax
    js .commit
    inc r8d                         ; MOVEFILE_REPLACE_EXISTING
    lea rcx,[original]
    lea rdx,[iniBuffer]
.compare:
    test eax,eax
    jz .commit
    dec eax
    mov r9b,[rcx+rax]
    cmp r9b,[rdx+rax]
    je .compare
    jmp .discard
.commit:
    lea rcx,[tempPath]
    lea rdx,[iniPath]
    call [MoveFileExW]
    test eax,eax
    jnz .done
    jmp .discard
.failed:
    mov rcx,[rsp+64]
    call [CloseHandle]
.discard:
    lea rcx,[tempPath]
    call [DeleteFileW]
.done:
    mov [editKey],0
finish saveSetting

appendEol:
    cmp [saveCRLF],0
    je .lf
    mov byte [r10],13
    inc r10
.lf:
    mov byte [r10],10
    inc r10
    ret
