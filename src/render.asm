; A single top-down 32bpp DIB and a monochrome mask back all icons.
; CreateIconIndirect takes a copy. No bitmap is ever selected in a DC.
frame freeSurface
    mov rcx,[colorBitmap]
    test rcx,rcx
    jz .mask
    call [DeleteObject]
    mov qword [colorBitmap],0
.mask:
    mov rcx,[maskBitmap]
    test rcx,rcx
    jz .done
    call [DeleteObject]
    mov qword [maskBitmap],0
.done:
    mov dword [side],0
finish freeSurface

; ECX = 16..MAX_ICON, EAX = success.
frame surface
    cmp [side],ecx
    je .ready
    mov [rsp+96],ecx
    call freeSurface
    mov eax,[rsp+96]
    mov [bmi+4],eax
    neg eax
    mov [bmi+8],eax
    xor ecx,ecx
    lea rdx,[bmi]
    xor r8d,r8d
    lea r9,[pixels]
    mov qword [rsp+32],0
    mov qword [rsp+40],0
    call [CreateDIBSection]
    test rax,rax
    jz .done
    mov [colorBitmap],rax
    mov ecx,[rsp+96]
    mov edx,ecx
    mov r8d,1
    mov r9d,1
    lea rax,[zeroMask]
    mov [rsp+32],rax
    call [CreateBitmap]
    test rax,rax
    jz .failed
    mov [maskBitmap],rax
    mov eax,[rsp+96]
    mov [side],eax
.ready:
    mov eax,1
    jmp .done
.failed:
    call freeSurface
    xor eax,eax
.done:
finish surface

; ECX = metric index. Prepare glyph IDs and a bounded UTF-16 tooltip.
; The longest string is under 64 WCHARs, szTip holds 128.
prepareText:
    lea rax,[titles]
    mov rdx,[rax+rcx*8]
    lea r8,[nid+NID_TIP]
    test ecx,ecx
    jnz .title
    cmp [sensorRole],ROLE_UNKNOWN
    jne .title
    lea rdx,[thermalTitle]
.title:
    movzx eax,word [rdx]
    add rdx,2
    test eax,eax
    jz .value
    mov [r8],ax
    add r8,2
    jmp .title
.value:
    mov dword [unitWidth],0
    lea rax,[values]
    mov eax,[rax+rcx*4]
    test eax,eax
    js .na
    mov r9d,10
    xor r10d,r10d
    lea r11,[digits+3]
.split:
    xor edx,edx
    div r9d
    dec r11
    mov [r11],dl
    inc r10d
    test eax,eax
    jnz .split
    mov [digitCount],r10d
    mov [digitStart],r11
.write:
    movzx eax,byte [r11]
    add al,'0'
    mov [r8],ax
    inc r11
    add r8,2
    dec r10d
    jnz .write
    cmp [unitsMode],0
    jl .legacy
    je .visible
    cmp [unitsMode],2
    je .unit
    cmp [digitCount],1
    je .visible
    jmp .unit
.legacy:
    cmp dword [showUnits],0
    je .unit
    cmp [unitPosition],0
    je .visible
    mov eax,[digitCount]
    imul eax,8
    add eax,8
    cmp [side],eax
    jb .unit
.visible:
    mov eax,[side]
    shr eax,2
    cmp eax,5
    jae .width
    mov eax,5
.width:
    mov [unitWidth],eax
    jmp .unit
.na:
    mov dword [digits],000C0B0Ah
    mov dword [digitCount],3
    lea rdx,[digits]
    mov [digitStart],rdx
    mov word [r8],'N'
    mov word [r8+2],'/'
    mov word [r8+4],'A'
    add r8,6
    cmp eax,STALE
    jne .unit
    lea rdx,[staleText]
.copy:
    movzx eax,word [rdx]
    test eax,eax
    jz .unit
    mov [r8],ax
    add r8,2
    add rdx,2
    jmp .copy
.unit:
    mov word [r8],' '
    test ecx,1
    jnz .percent
    mov word [r8+2],0B0h
    mov word [r8+4],'C'
    add r8,6
    test ecx,ecx
    jnz .end
    cmp dword [values+CPU_TEMP],0
    jge .measured
    lea rdx,[disabledTip]
    cmp [gsaSource],0
    je .reason
    lea rdx,[noMapping]
    cmp [channel],-1
    je .reason
    lea rdx,[noReading]
    cmp dword [values+CPU_TEMP],STALE
    jne .reason
    lea rdx,[oldReading]
.reason:
    mov ax,[rdx]
    test ax,ax
    jz .end
    mov [r8],ax
    add r8,2
    add rdx,2
    jmp .reason
.measured:
    lea rdx,[sourceLine]
.source:
    mov ax,[rdx]
    add rdx,2
    test ax,ax
    jz .index
    mov [r8],ax
    add r8,2
    jmp .source
.index:
    mov eax,[channel]
    add eax,'0'
    mov [r8],ax
    add r8,2
.end:
    mov word [r8],0
    ret
.percent:
    mov word [r8+2],'%'
    mov word [r8+4],0
    ret

; ECX = metric index. EAX = opaque ARGB, same byte order as BGRA DIB.
inkColor:
    lea rax,[values]
    mov edx,[rax+rcx*4]
    mov eax,[unavailableColor]
    test edx,edx
    js .done
    cmp dword [thermal],0
    je .normal
    test ecx,1
    jnz .normal
    lea r8,[limits]
    mov eax,[criticalColor]
    cmp edx,[r8+rcx*4+4]
    jae .done
    mov eax,[warningColor]
    cmp edx,[r8+rcx*4]
    jae .done
.normal:
    mov edx,[light]
    mov eax,[colorPreset]
    cmp eax,6
    jae .custom
    shl eax,4
    lea r8,[presets]
    add r8,rax
    shr ecx,1
    lea ecx,[rcx+rdx*2]
    mov eax,[r8+rcx*4]
    jmp .done
.custom:
    lea eax,[rcx+rdx*4]
    lea r8,[metricColors]
    mov eax,[r8+rax*4]
    test eax,eax
    jns .done
    shr ecx,1
    lea ecx,[rcx+rdx*2]
    lea rax,[palette]
    mov eax,[rax+rcx*4]
.done:
    or eax,0FF000000h
    ret

; ECX = ID, EDX = left, R8D/R9D = destination dimensions.
; Sample pixel centers from native 4x7, 5x7 or square 5x5 masks.
glyph:
    match =1, PREVIEW { include '../tests/bounds.inc' }
    mov dword [rsp+24],5
    mov dword [rsp+28],7
    mov rax,[face]
    cmp ecx,10
    jb .digit
    lea rax,[commonGlyphs-10*8]
    cmp ecx,13
    jb .na
    mov dword [rsp+28],5
    jmp .mask
.na:
    cmp r8d,4
    jne .mask
    lea rax,[compactNA-10*8]
    jmp .compact
.digit:
    cmp r8d,4
    jne .mask
    add rax,80
.compact:
    mov dword [rsp+24],4
.mask:
    lea rax,[rax+rcx*8]
    mov [rsp+8],rax
    mov [rsp+16],r8d
    mov [rsp+20],r9d
    mov eax,[glyphTop]
    imul eax,[side]
    add eax,edx
    mov r11,[pixels]
    lea r11,[r11+rax*4]
    xor r10d,r10d
.row:
    lea eax,[r10*2+1]
    imul eax,[rsp+28]
    xor edx,edx
    div dword [rsp+20]
    shr eax,1
    mov rcx,[rsp+8]
    movzx r8d,byte [rcx+rax]
    xor r9d,r9d
.pixel:
    lea eax,[r9*2+1]
    imul eax,[rsp+24]
    xor edx,edx
    div dword [rsp+16]
    shr eax,1
    mov ecx,[rsp+24]
    dec ecx
    sub ecx,eax
    bt r8d,ecx
    jnc .next
    mov eax,[ink]
    mov [r11+r9*4],eax
.next:
    inc r9d
    cmp r9d,[rsp+16]
    jb .pixel
    mov eax,[side]
    lea r11,[r11+rax*4]
    inc r10d
    cmp r10d,[rsp+20]
    jb .row
    ret

; ECX = metric. One shared DIB, no allocations during layout.
frame raster
    mov [rsp+96],ecx
    mov eax,[glyphStyle]
    cmp eax,5
    jb .style
    lea rdx,[metricStyles]
    mov eax,[rdx+rcx*4]
    test eax,eax
    cmovs eax,[globalStyle]
.style:
    imul eax,160
    lea rdx,[font]
    add rax,rdx
    mov [face],rax
    call prepareText
    mov ecx,[rsp+96]
    call inkColor
    mov [ink],eax
    mov ecx,[side]
    imul ecx,ecx
    mov rdx,[pixels]
.clear:
    dec ecx
    mov dword [rdx+rcx*4],0
    jnz .clear
    mov eax,[side]
    shr eax,4
    mov [gap],eax
    mov ecx,eax                     ; left margin
    mov edx,[side]
    sub edx,eax                     ; right (exclusive)
    mov r8d,edx                     ; bottom (exclusive)
    mov r9d,eax                     ; top
    cmp [unitWidth],0
    jne .withUnit
    cmp [digitCount],3
    jne .space
    ; Keep narrow N/A and unitless triples near a 4:9 aspect ratio.
    mov r9d,[side]
    shr r9d,3
    mov r8d,[side]
    sub r8d,r9d
    jmp .space
.withUnit:
    cmp [side],18
    jae .inset
    inc edx                         ; 16px: 1 + 4 + 1 + 4 + 1 + 5
.inset:
    sub edx,[unitWidth]
    mov [unitLeft],edx
    sub edx,eax
    cmp [digitCount],3
    jne .short
    cmp [unitsMode],0
    jge .stack
    cmp [unitPosition],0
    jne .space
.stack:
    ; 16px: three 4x8 glyphs at y=7 below a 5x5 unit at y=1.
    mov edx,r8d
    add r9d,[unitWidth]
    add r9d,eax
    jmp .space
.short:
    ; Reduce vertical stretch in the narrow side-by-side layout.
    add r9d,eax
    sub r8d,eax
.space:
    sub r8d,r9d
    mov [rsp+80],r8d
    mov [glyphTop],r9d
    sub edx,ecx
    cmp [digitCount],1
    jne .layout
    mov eax,edx
    shr eax,3
    add ecx,eax
    sub edx,eax
    sub edx,eax
.layout:
    mov [rsp+72],ecx                 ; left
    mov [rsp+64],edx                 ; remaining pixels
    mov edx,[digitCount]
    mov [rsp+56],edx
    mov rax,[digitStart]
    mov [rsp+48],rax
.next:
    mov ecx,[rsp+56]
    mov eax,[rsp+64]
    add eax,[gap]
    xor edx,edx
    div ecx
    sub [rsp+64],eax
    mov edx,[rsp+72]
    add [rsp+72],eax
    sub eax,[gap]
    mov r8d,eax
    mov r9d,[rsp+80]
    mov rcx,[rsp+48]
    movzx ecx,byte [rcx]
    call glyph
    inc qword [rsp+48]
    dec dword [rsp+56]
    jnz .next
    mov r8d,[unitWidth]
    test r8d,r8d
    jz .done
    mov edx,[unitLeft]
    mov eax,[gap]
    mov [glyphTop],eax
    mov r9d,r8d
    mov ecx,13                        ; %
    test dword [rsp+96],1
    jnz .unit
    inc ecx                           ; degree only
.unit:
    call glyph
.done:
finish raster
