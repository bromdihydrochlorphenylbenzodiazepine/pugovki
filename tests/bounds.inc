; PREVIEW only, inside glyph. Check the entire destination rectangle
; before touching the DIB. mockCase tracks the previous exclusive right.
    cmp [mockCase],-1
    je .reject
    cmp r8d,4
    jb .reject
    cmp r9d,5
    jb .reject
    cmp edx,[side]
    jae .reject
    mov eax,[glyphTop]
    cmp eax,[side]
    jae .reject
    add eax,r9d
    cmp eax,[side]
    jae .reject
    lea eax,[rdx+r8]
    cmp eax,[side]
    ja .reject
    cmp ecx,13
    jae .unitBounds
    cmp edx,[mockCase]
    jbe .reject
    mov [mockCase],eax
    jmp .checked
.unitBounds:
    cmp edx,[mockCase]
    ja .checked
    ; An overlapping x range is allowed only for a stacked triple.
    cmp [digitCount],3
    jne .reject
    cmp [unitsMode],0
    jge .stacked
    cmp [unitPosition],0
    jne .reject
.stacked:
    mov eax,[glyphTop]
    add eax,r9d
    cmp eax,[stackedTop]
    jb .checked
.reject:
    mov [mockCase],-1
    ret
.checked:
    mov eax,[glyphTop]
    mov [stackedTop],eax
