FIRMWARE_CAP = 65536

; One bounded RSMB snapshot before creating the window.
frame detectHardware
    mov ecx,52534D42h
    xor edx,edx
    lea r8,[firmware]
    mov r9d,FIRMWARE_CAP
    call [GetSystemFirmwareTable]
    lea rcx,[firmware]
    mov edx,eax
    call parseFirmware
finish detectHardware

; RCX RawSMBIOSData, EDX bytes returned (may exceed capacity).
; Store pointers only to terminated strings. A malformed record or duplicate
; identity invalidates the snapshot. Missing string indices remain null.
frame parseFirmware
    call clearBoard
    cmp edx,8
    jb .done
    cmp edx,FIRMWARE_CAP
    ja .done
    lea r10,[rcx+rdx]
    sub edx,8
    cmp [rcx+4],edx
    jne .done
    lea r11,[rcx+8]
.record:
    lea rax,[r11+6]
    cmp rax,r10
    ja .bad
    movzx eax,byte [r11+1]
    cmp eax,4
    jb .bad
    lea r8,[r11+rax]
    mov r9,r8
.end:
    inc r9
    cmp r9,r10
    jae .bad
    cmp word [r9-1],0
    jne .end
    movzx ecx,byte [r11]
    cmp ecx,127
    je .terminator
    test ecx,ecx
    jz .bios
    cmp ecx,2
    jne .next
    cmp eax,8
    jb .bad
    mov edx,2
    jmp .fields
.bios:
    cmp eax,12h
    jb .bad
    xor edx,edx
.fields:
    bts [boardSeen],ecx
    jc .bad
    sub r11,rdx
    ; Type 0 needs only the BIOS version (index at offset 5).
    test edx,edx
    jnz .field
    inc edx
.field:
    movzx ecx,byte [r11+rdx+4]
    test ecx,ecx
    jz .advance
    mov rax,r8
.string:
    cmp rax,r9
    jae .advance
    cmp byte [rax],0
    je .advance
    dec ecx
    jz .found
.skip:
    inc rax
    cmp byte [rax-1],0
    jne .skip
    jmp .string
.found:
    lea rcx,[biosVersion-8]
    mov [rcx+rdx*8],rax
.advance:
    inc edx
    cmp edx,2
    je .next
    cmp edx,5
    jb .field
.next:
    lea r11,[r9+1]
    jmp .record
.terminator:
    cmp eax,4
    jne .bad
    cmp byte [r8],0
    je .match
.bad:
    call clearBoard
    jmp .done
.match:
    mov rcx,[manufacturer]
    test rcx,rcx
    jz .done
    lea rdx,[gigabyteName]
    call lookup
    test eax,eax
    jz .done
    mov [gigabyteBoard],1
    xor r10d,r10d
.row:
    xor r11d,r11d
.fieldMatch:
    lea rax,[boardProduct]
    cmp r11d,2
    jb .board
    lea rax,[biosVersion-16]
.board:
    mov rcx,[rax+r11*8]
    lea eax,[r10+r10*2]
    add eax,r11d
    lea rdx,[boardRows]
    movzx eax,word [rdx+rax*2]
    test eax,eax                     ; zero offset = unspecified revision/BIOS
    jz .matched
    test rcx,rcx
    jz .nextRow
    add rdx,rax
    call lookup
    test eax,eax
    jz .nextRow
.matched:
    inc r11d
    cmp r11d,3
    jb .fieldMatch
    inc r10d
    mov [knownBoard],r10d
    jmp .done
.nextRow:
    inc r10d
    cmp r10d,BOARD_COUNT
    jb .row
.done:
finish parseFirmware

clearBoard:
    xor eax,eax
    mov [knownBoard],eax
    mov [gigabyteBoard],eax
    mov [boardSeen],eax
    mov [biosVersion],rax
    mov [manufacturer],rax
    mov [boardProduct],rax
    mov [boardVersion],rax
    ret

; A negative channel disables WMI. Only a mapped input gets the CPU title.
selectChannel:
    mov [channel],-1
    mov [sensorRole],ROLE_NONE
    cmp [gsaSource],0
    je .done
    mov eax,[gsaSensor]
    mov ecx,[knownBoard]
    test ecx,ecx
    jz .manual
    lea rdx,[boardChannels-1]
    movzx ecx,byte [rdx+rcx]
    cmp eax,AUTO_SENSOR
    je .mapped
    cmp eax,ecx
    jne .manual
.mapped:
    mov [channel],ecx
    mov [sensorRole],ROLE_BOARD_CPU
    ret
.manual:
    ; Explicit vendor and numeric ID allow one channel without asserting CPU.
    cmp [gigabyteBoard],1
    jne .done
    cmp [gsaSource],1
    jne .done
    cmp eax,5
    ja .done
    mov [channel],eax
    mov [sensorRole],ROLE_UNKNOWN
.done:
    ret
