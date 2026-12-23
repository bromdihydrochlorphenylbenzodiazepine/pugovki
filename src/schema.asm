; RCX BSTR text, RDX canonical GUID without braces. ASCII hex only.
matchGuid:
    xor eax,eax
    xor r8d,r8d
    cmp word [rcx],'{'
    jne .next
    add rcx,2
    inc r8d
.next:
    movzx r9d,word [rcx]
    cmp r9d,'a'
    jb .compare
    cmp r9d,'f'
    ja .done
    sub r9d,32
.compare:
    cmp r9w,[rdx]
    jne .done
    add rcx,2
    add rdx,2
    cmp word [rdx],0
    jne .next
    test r8d,r8d
    jz .end
    cmp word [rcx],'}'
    jne .done
    add rcx,2
.end:
    cmp word [rcx],0
    sete al
.done:
    ret

; Require exactly id (input), value and optionally ReturnValue (output).
; The caller releases signatures and any remaining qualifier on all paths.
frame checkSchema
    lea rdx,[gsaMethod]
    xor r8d,r8d
    lea r9,[signature]
    lea rax,[outSignature]
    mov [rsp+32],rax
    wcall classObject,19
    jnz .fail
    lea rdx,[gsaMethod]
    lea r8,[qualifiers]
    wcall classObject,25
    jnz .fail
    cmp [qualifiers],0
    je .fail
    lea rdx,[methodIdName]
    xor r8d,r8d
    lea r9,[dataVariant]
    mov [rsp+32],r8
    wcall qualifiers,3
    jnz .fail
    call checkMethodId
    jne .fail
    mov word [dataVariant],0
    releaseGsa qualifiers
    mov dword [rsp+88],0              ; input then output
.list:
    mov ecx,[rsp+88]
    lea rax,[signature]
    mov rax,[rax+rcx*8]
    test rax,rax
    jz .fail
    mov [rsp+72],rax
    mov dword [rsp+80],0
    mov edx,40h                        ; WBEM_FLAG_NONSYSTEM_ONLY
    wcall rsp+72,8
    jnz .fail
.next:
    xor edx,edx
    xor r8d,r8d
    lea r9,[dataVariant]
    mov [rsp+32],r8
    mov [rsp+40],r8
    wcall rsp+72,9
    cmp eax,40005h                     ; WBEM_S_NO_MORE_DATA
    je .end
    test eax,eax
    jnz .fail
    lea rcx,[dataVariant]
    call [VariantClear]
    inc dword [rsp+80]
    mov eax,[rsp+88]
    inc eax
    cmp [rsp+80],eax
    jbe .next
    jmp .fail
.end:
    wcall rsp+72,10
    jnz .fail
    cmp dword [rsp+80],1
    jb .fail
    je .required
    lea rdx,[gsaReturn]
    mov dword [rsp+60],11             ; CIM_BOOLEAN
    jmp .get
.required:
    lea rdx,[gsaId]
    cmp dword [rsp+88],0
    je .byte
    lea rdx,[gsaValue]
.byte:
    mov dword [rsp+60],17             ; CIM_UINT8
.get:
    xor r8d,r8d
    lea r9,[dataVariant]
    lea rax,[rsp+56]
    mov [rsp+32],rax
    mov [rsp+40],r8
    mov [rsp+56],r8d
    wcall rsp+72,4
    jnz .fail
    mov eax,[rsp+56]
    cmp eax,[rsp+60]
    jne .fail
    lea rcx,[dataVariant]
    call [VariantClear]
    dec dword [rsp+80]
    jnz .required
    inc dword [rsp+88]
    cmp dword [rsp+88],2
    jb .list
    mov eax,1
    jmp .done
.fail:
    xor eax,eax
.done:
finish checkSchema
