; ASCII syntax in UTF-8. Never consult the working directory or a
; registry-backed profile API. Invalid input leaves defaults in place.
INI_CAP = 65536
PATH_CAP = 32768
GENERIC_READ = 80000000h
OPEN_EXISTING = 3

frame loadConfig
    mov [recoveredIcons],0
    lea rax,[defaults]
    lea rdx,[config]
    mov ecx,CONFIG_BYTES/4
.default:
    dec ecx
    mov r8d,[rax+rcx*4]
    mov [rdx+rcx*4],r8d
    jnz .default
    mov word [iniPath],0
    xor ecx,ecx
    lea rdx,[iniPath]
    mov r8d,PATH_CAP
    call [GetModuleFileNameW]
    test eax,eax
    jz .invalid
    cmp eax,PATH_CAP
    jae .invalid
    lea rdx,[iniPath]
.find:
    dec eax
    js .invalid
    cmp word [rdx+rax*2],'\'
    jne .find
    inc eax
    cmp eax,PATH_CAP-INI_NAME_LEN
    ja .invalid
    lea rcx,[rdx+rax*2]
    lea rdx,[iniName]
    mov eax,INI_NAME_LEN
.copy:
    dec eax
    mov r8w,[rdx+rax*2]
    mov [rcx+rax*2],r8w
    jnz .copy
    call readIni
    mov ecx,eax
    call parseIni
    jmp .done
.invalid:
    mov word [iniPath],0
.done:
finish loadConfig

; Return byte count, -1 for a missing file, -2 for all other errors.
frame readIni
    lea rcx,[iniPath]
    mov edx,GENERIC_READ
    mov r8d,7                        ; share read/write/delete
    cmp [editKey],0
    je .open
    mov r8d,1                        ; avoid reading a concurrent writer
.open:
    xor r9d,r9d
    mov qword [rsp+32],OPEN_EXISTING
    mov qword [rsp+40],80h
    mov qword [rsp+48],0
    call [CreateFileW]
    cmp rax,-1
    jne .opened
    call [GetLastError]
    cmp eax,2
    mov eax,-2
    jne .done
    inc eax
    jmp .done
.opened:
    mov dword [rsp+80],-2
    mov [rsp+96],rax
    mov rcx,rax
    lea rdx,[rsp+72]
    call [GetFileSizeEx]
    test eax,eax
    jz .close
    cmp qword [rsp+72],INI_CAP
    ja .close
    mov rcx,[rsp+96]
    lea rdx,[iniBuffer]
    mov r8d,INI_CAP+1
    lea r9,[rsp+64]
    mov qword [rsp+32],0
    call [ReadFile]
    test eax,eax
    jz .close
    mov ecx,[rsp+64]
    cmp ecx,[rsp+72]
    jne .close
    mov [rsp+80],ecx
.close:
    mov rcx,[rsp+96]
    call [CloseHandle]
    mov eax,[rsp+80]
.done:
finish readIni

; ECX = byte count in iniBuffer. Reject NULs before applying any keys.
; [rsp+96] next line, [88] section, [80] key, [72] value.
frame parseIni
    cmp ecx,INI_CAP
    ja .done
    lea rdx,[iniBuffer]
    mov byte [rdx+rcx],0
    test ecx,ecx
    jz .done
.check:
    dec ecx
    cmp byte [rdx+rcx],0
    je .invalid
    test ecx,ecx
    jnz .check
    mov eax,[rdx]
    and eax,0FFFFFFh
    cmp eax,0BFBBEFh
    jne .begin
    add rdx,3
.begin:
    mov dword [rsp+88],0
    mov dword [rsp+48],0           ; valid [colors] preset seen
.line:
    mov [rsp+56],rdx
    mov rcx,rdx
.scan:
    mov al,[rdx]
    test al,al
    jz .last
    cmp al,10
    je .end
    cmp al,13
    je .end
    cmp al,';'
    je .comment
    inc rdx
    jmp .scan
.comment:
    mov byte [rdx],0
.skipComment:
    inc rdx
    cmp byte [rdx],0
    je .last
    cmp byte [rdx],10
    jne .skipComment
.end:
    mov byte [rdx],0
    inc rdx
    jmp .process
.last:
    xor edx,edx
.process:
    mov [rsp+96],rdx
    call trim
    cmp byte [rax],0
    je .next
    cmp byte [rax],'#'
    je .next
    cmp byte [rax],'['
    jne .pair
    mov rcx,rax
    lea rdx,[sections]
    call lookup
    mov edx,[editSection]
    cmp [rsp+88],edx
    jne .section
    mov rdx,[rsp+56]
    mov [sectionEnd],rdx
.section:
    mov [rsp+88],eax
    jmp .next
.pair:
    cmp dword [rsp+88],0
    je .next
    mov [rsp+80],rax
.find:
    cmp byte [rax],0
    je .next
    cmp byte [rax],'='
    je .split
    inc rax
    jmp .find
.split:
    mov byte [rax],0
    lea rcx,[rax+1]
    call trim
    mov [rsp+72],rax
    mov rcx,[rsp+80]
    call trim
    mov rcx,rax
    cmp [editKey],0
    je .load
    ; Index only the requested token in a fresh copy. Never apply
    ; externally edited sensor or display settings during a save.
    mov edx,[editSection]
    cmp [rsp+88],edx
    je .matchKey
    cmp edx,3
    jne .next
    cmp dword [rsp+88],2
    jne .next
    lea rdx,[legacyPresetKey]
    call lookup
    cmp eax,1
    je .obsolete
    jmp .next
.matchKey:
    mov rdx,[editKey]
    call lookup
    cmp eax,1
    jne .next
    cmp [editStart],0
    jne .obsolete
    mov rax,[rsp+72]
    mov [editStart],rax
.token:
    cmp byte [rax],0
    je .tokenEnd
    inc rax
    jmp .token
.tokenEnd:
    mov [editEnd],rax
    jmp .next
.obsolete:
    ; Remove redundant assignments, keeping inline comments as separate lines.
    mov rax,[rsp+56]
    lea rdx,[iniBuffer]
    sub rax,rdx
    lea rdx,[original]
    lea r8,[skipBytes]
.omit:
    mov cl,[rdx+rax]
    test cl,cl
    jz .next
    cmp cl,';'
    je .next
    bts [r8],eax
    inc eax
    cmp cl,13
    jne .checkLF
    cmp byte [rdx+rax],10
    je .omit
    jmp .next
.checkLF:
    cmp cl,10
    jne .omit
    jmp .next
.load:
    cmp dword [rsp+88],2
    jne .metric
    lea rdx,[visualKeys]
    call lookup
    test eax,eax
    jz .standard
    cmp eax,2
    jne .selectVisual
    cmp dword [rsp+48],0
    jne .next
.selectVisual:
    dec eax
    mov [rsp+64],eax
    lea rdx,[visualLists]
    mov rdx,[rdx+rax*8]
    mov rcx,[rsp+72]
    call lookup
    dec eax
    jns .visual
    cmp dword [rsp+64],1
    jne .next
    lea rdx,[oldPreset]
    mov rcx,[rsp+72]
    call lookup
    test eax,eax
    jz .next                       ; legacy Arctic maps to Sapphire (1)
.visual:
    cmp dword [rsp+88],3
    jne .storeVisual
    mov dword [rsp+48],1
.storeVisual:
    mov ecx,[rsp+64]
    lea rdx,[visual]
    mov [rdx+rcx*4],eax
    jmp .next
.metric:
    ; Metric names are shared between [display] and [colors].
    cmp dword [rsp+88],3
    jne .standard
    lea rdx,[presetKey]
    call lookup
    test eax,eax
    jz .metricColor
    mov eax,2
    jmp .selectVisual
.metricColor:
    lea rdx,[colorKeys]
    call lookup
    test eax,eax
    jz .standard
    add eax,KEY_OVERRIDE-1
    mov [rsp+64],eax
    mov rcx,[rsp+72]
    lea rdx,[inheritKey]
    call lookup
    test eax,eax
    mov eax,-1
    jnz .save
    mov rcx,[rsp+72]
    jmp .color
.standard:
    lea rdx,[keys]
    call lookup
    test eax,eax
    jz .next
    dec eax
    lea rdx,[groups]
    movzx ecx,byte [rdx+rax]
    cmp ecx,[rsp+88]
    jne .next
    mov [rsp+64],eax
    mov rcx,[rsp+72]
    cmp eax,KEY_ADAPTER
    jne .type
    lea rdx,[autoKey]
    call lookup
    test eax,eax
    mov eax,-1
    jnz .save
    mov rcx,[rsp+72]
    call decimal
    cmp eax,65535
    jbe .save
    jmp .next
.type:
    cmp eax,KEY_POSITION
    jb .hardware
    lea rdx,[positions]
    je .enum
    lea rdx,[styles]
.enum:
    call lookup
    dec eax
    cmp eax,5
    jb .save
    mov eax,-1
    ; Unknown overrides inherit, global defaults to classic/top_right.
    cmp dword [rsp+64],KEY_POSITION+1
    ja .save
    xor eax,eax
    jmp .save
.hardware:
    cmp eax,KEY_SOURCE
    je .source
    cmp eax,KEY_SENSOR
    jne .ordinary
    lea rdx,[autoKey]
    call lookup
    test eax,eax
    mov eax,AUTO_SENSOR
    jnz .save
    mov rcx,[rsp+72]
    call decimal
    cmp eax,5
    jbe .save
    mov eax,-1
    jmp .save
.source:
    lea rdx,[sources]
    call lookup
    test eax,eax
    jz .save
    dec eax
    jmp .save
.ordinary:
    cmp eax,KEY_INTERVAL
    je .interval
    cmp eax,KEY_COLOR
    jb .boolean
    cmp eax,KEY_THERMAL
    jb .color
    je .boolean
    call decimal
    cmp eax,150
    jbe .save
    jmp .next
.boolean:
    call decimal
    cmp eax,1
    jbe .save
    jmp .next
.interval:
    call decimal
    cmp eax,250
    jb .next
    cmp eax,10000
    ja .next
    jmp .save
.color:
    call rgb
    cmp eax,-1
    je .next
.save:
    mov ecx,[rsp+64]
    lea rdx,[config]
    mov [rdx+rcx*4],eax
.next:
    mov rdx,[rsp+96]
    test rdx,rdx
    jnz .line
    cmp [editKey],0
    je .validate
    mov edx,[editSection]
    cmp [rsp+88],edx
    jne .done
    mov [sectionEnd],-1
    jmp .done
.validate:
    ; A completely hidden instance would have no path to Exit.
    mov rax,qword [enabled]
    or rax,qword [enabled+8]
    jnz .thresholds
    mov [recoveredIcons],1
    mov rax,100000001h
    mov qword [enabled],rax
    mov qword [enabled+8],rax
.thresholds:
    cmp dword [gsaSensor],AUTO_SENSOR
    jbe .valid
    mov dword [gsaSource],0
    mov dword [gsaSensor],AUTO_SENSOR
.valid:
    lea rdx,[limits]
    lea rcx,[defaults+(limits-config)]
    mov eax,[rdx]
    cmp eax,[rdx+4]
    jb .gpu
    mov rax,[rcx]
    mov [rdx],rax
.gpu:
    mov eax,[rdx+8]
    cmp eax,[rdx+12]
    jb .done
    mov rax,[rcx+8]
    mov [rdx+8],rax
    jmp .done
.invalid:
    mov [editStart],-1
.done:
finish parseIni

; RCX = mutable ASCIIZ. RAX = trimmed substring, possibly empty.
trim:
    mov rax,rcx
.left:
    cmp byte [rax],' '
    je .step
    cmp byte [rax],9
    jne .scan
.step:
    inc rax
    jmp .left
.scan:
    mov rcx,rax
    mov rdx,rax
.right:
    mov r8b,[rcx]
    test r8b,r8b
    jz .end
    inc rcx
    cmp r8b,' '
    je .right
    cmp r8b,9
    je .right
    mov rdx,rcx
    jmp .right
.end:
    mov byte [rdx],0
    ret

; RCX = ASCIIZ input, RDX = double-NUL lowercase table. Return
; one-based ordinal or zero. Only ASCII letters are case folded.
lookup:
    mov eax,1
.start:
    mov r8,rcx
.compare:
    movzx r9d,byte [r8]
    sub r9d,'A'
    cmp r9d,25
    ja .same
    add r9d,32
.same:
    add r9d,'A'
    cmp r9b,[rdx]
    jne .skip
    test r9b,r9b
    jz .found
    inc r8
    inc rdx
    jmp .compare
.skip:
    cmp byte [rdx],0
    lea rdx,[rdx+1]
    jne .skip
    inc eax
    cmp byte [rdx],0
    jne .start
    xor eax,eax
.found:
    ret

; RCX = ASCIIZ, EAX = integer or -1. Bound before multiplication.
decimal:
    xor eax,eax
.next:
    movzx edx,byte [rcx]
    sub edx,'0'
    cmp edx,9
    ja .bad
    cmp eax,6553
    ja .bad
    imul eax,eax,10
    add eax,edx
    inc rcx
    cmp byte [rcx],0
    jne .next
    ret
.bad:
    mov eax,-1
    ret

rgb:
    cmp byte [rcx],'#'
    jne .bad
    mov r8d,6
    xor eax,eax
.next:
    inc rcx
    movzx edx,byte [rcx]
    sub edx,'0'
    cmp edx,9
    jbe .digit
    or edx,20h
    sub edx,'a'-'0'
    cmp edx,5
    ja .bad
    add edx,10
.digit:
    shl eax,4
    or eax,edx
    dec r8d
    jnz .next
    cmp byte [rcx+1],0
    jne .bad
    ret
.bad:
    mov eax,-1
    ret
