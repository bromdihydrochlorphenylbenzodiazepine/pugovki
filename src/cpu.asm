; RCX = current, RDX = previous {idle,kernel,user}. EAX = % or STALE.
; Leaf, volatile GPRs. The dividend uses the full RDX:RAX product.
cpuDelta:
    mov r8,[rcx]
    sub r8,[rdx]
    jc .bad
    mov r9,[rcx+8]
    sub r9,[rdx+8]
    jc .bad
    cmp r8,r9                      ; kernel time includes idle
    ja .bad
    mov rax,[rcx+16]
    sub rax,[rdx+16]
    jc .bad
    add r9,rax
    jc .bad
    jz .bad
    mov rax,r9
    sub rax,r8
    mov ecx,100
    mul rcx
    mov rcx,r9
    shr rcx,1
    add rax,rcx
    adc rdx,0
    div r9
    ret
.bad:
    mov eax,STALE
    ret

frame sampleCpu
    lea rcx,[rsp+40]
    lea rdx,[rsp+48]
    lea r8,[rsp+56]
    call [GetSystemTimes]
    test eax,eax
    jz .failed
    mov eax,UNAVAILABLE
    cmp byte [baseline],0
    je .save
    lea rcx,[rsp+40]
    lea rdx,[previous]
    call cpuDelta
.save:
    movups xmm0,[rsp+40]
    movups [previous],xmm0
    mov rdx,[rsp+56]
    mov [previous+16],rdx
    mov byte [baseline],1
    jmp .done
.failed:
    mov byte [baseline],0
    mov eax,STALE
.done:
    mov [values+CPU_USAGE],eax
finish sampleCpu
