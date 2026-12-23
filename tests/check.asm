; Separate entry point. Production excludes this entire file.
frame testStart
if MENU_TEST
    include 'menu_test.inc'
end if
match =1, PREVIEW { include 'preview.inc' }
match =1, LIVE {
    ; Optional hardware probe. TEST + LIVE only, no fixture or UI.
    call detectHardware
    call loadConfig
    call selectChannel
    call resetSensors
    call sample
    mov ecx,1200
    call [Sleep]
    call sample
    call stopGsa
    call collectGsa
    mov ecx,-11
    call [GetStdHandle]
    mov rcx,rax
    mov eax,[knownBoard]
    mov [rsp+40],eax
    xor eax,eax
    cmp [channel],-1
    setne al
    mov [rsp+44],eax
    mov eax,[channel]
    mov [rsp+48],eax
    mov eax,[sensorRole]
    mov [rsp+52],eax
    mov rax,qword [values]
    mov [rsp+56],rax
    mov rax,qword [values+8]
    mov [rsp+64],rax
    mov eax,[liveStatus]
    mov [rsp+72],eax
    lea rdx,[rsp+40]
    mov r8d,36
    lea r9,[rsp+88]
    mov qword [rsp+32],0
    call [WriteFile]
    xor ecx,ecx
    jmp .exit
}
    lea rcx,[newTimes]
    lea rdx,[oldTimes]
    call cpuDelta
    cmp eax,75
    jne .cpu
    lea rcx,[oldTimes]
    mov rdx,rcx
    call cpuDelta
    cmp eax,STALE
    jne .cpu
    lea rcx,[oldTimes]
    lea rdx,[newTimes]
    call cpuDelta
    cmp eax,STALE
    jne .cpu
    lea rcx,[invalidTimes]
    lea rdx,[oldTimes]
    call cpuDelta
    cmp eax,STALE
    jne .cpu
    lea rcx,[idleTimes]
    lea rdx,[oldTimes]
    call cpuDelta
    test eax,eax
    jnz .cpu
    lea rcx,[busyTimes]
    lea rdx,[oldTimes]
    call cpuDelta
    cmp eax,100
    jne .cpu
    mov qword [selectedLuid],0ABCDh
    xor ecx,ecx
    xor edx,edx
    call busiest
    cmp eax,UNAVAILABLE
    jne .gpu
    mov ecx,5
    lea rdx,[samples]
    call busiest
    cmp eax,73
    jne .gpu
    mov ecx,3
    lea rdx,[saturated]
    call busiest
    cmp eax,100
    jne .gpu
    mov ecx,4
    lea rdx,[ignored]
    call busiest
    cmp eax,UNAVAILABLE
    jne .gpu
    mov dword [perfData+PERF_TEMP],1045
    call checkD0
    test eax,eax
    jne .gpu
    mov byte [perfData+PERF_POWER],1
    call temperature
    cmp eax,105
    jne .gpu
    mov byte [perfData+PERF_POWER],2
    call temperature
    cmp eax,UNAVAILABLE
    jne .gpu
    mov byte [perfData+PERF_POWER],1
    mov dword [perfData+PERF_TEMP],0
    call temperature
    cmp eax,UNAVAILABLE
    jne .gpu
    mov dword [perfData+PERF_TEMP],1501
    call temperature
    cmp eax,UNAVAILABLE
    jne .gpu
    ; A real empty PDH query must never be reported as 0% load.
    xor ecx,ecx
    xor edx,edx
    lea r8,[pdhQuery]
    call [PdhOpenQueryW]
    test eax,eax
    jnz .gpu
    call readCounters
    test eax,eax
    jns .gpu
    call closeCounters
    mov byte [thermalUnsupported],1
    mov eax,4
    call changeSources
    cmp byte [thermalUnsupported],0
    jne .gpu
    call loadConfig
    mov ecx,-11
    call [GetStdHandle]
    mov rcx,rax
    lea rdx,[config]
    mov r8d,CONFIG_BYTES
    lea r9,[rsp+64]
    mov qword [rsp+32],0
    call [WriteFile]
    include 'compatibility.inc'
    ; Exercise the real read routine without contacting a hardware provider.
    mov word [dataVariant],3
    mov dword [dataVariant+8],293
    call checkMethodId
    jne .gsa
    mov dword [dataVariant+8],294
    call checkMethodId
    je .gsa
    mov word [dataVariant],0
    mov [gsaSource],2
    mov [gsaSensor],AUTO_SENSOR
    lea rcx,[boardFixture]
    mov edx,fixtureSize-1
    call parseFirmware
    call selectChannel
    cmp [channel],-1
    jne .gsa
    lea rcx,[boardFixture]
    mov edx,fixtureSize
    call parseFirmware
    call selectChannel
    cmp [channel],2
    jne .gsa
    mov [gsaSource],1
    mov [gsaSensor],2
    call selectChannel
    mov dword [values],37
    xor ecx,ecx
    call prepareText
    lea rcx,[nid+NID_TIP]
    lea rdx,[cpuTip]
    call [lstrcmpiW]
    test eax,eax
    jnz .gsa
    mov dword [values],UNAVAILABLE
    mov [gsaSource],2
    mov [gsaSensor],3
    call selectChannel
    cmp [channel],-1
    jne .gsa
    ; Feed a different board, wrong BIOS, missing index and truncated header.
    lea rax,[boardFixture]
    lea rdx,[firmware]
    mov ecx,fixtureSize
.copyBoard:
    dec ecx
    mov r8b,[rax+rcx]
    mov [rdx+rcx],r8b
    jnz .copyBoard
    mov byte [firmware+fixtureSize-10],'9'
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    cmp [knownBoard],0
    jne .gsa
    mov byte [firmware+fixtureSize-10],'.'
    mov byte [firmware+productOffset],'X'
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    cmp [knownBoard],0
    jne .gsa
    mov [gsaSensor],AUTO_SENSOR
    call selectChannel
    cmp [channel],-1
    jne .gsa
    mov [gsaSource],1
    call selectChannel
    cmp [channel],-1
    jne .gsa
    mov [gsaSensor],2
    call selectChannel
    cmp [channel],2
    jne .gsa
    cmp [sensorRole],ROLE_UNKNOWN
    jne .gsa
    mov [gsaSource],2
    mov byte [firmware+productOffset],'Z'
    mov byte [firmware+versionOffset],'G'
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    cmp [knownBoard],0
    jne .gsa
    mov byte [firmware+versionOffset],'F'
    mov byte [firmware+13],255
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    cmp [biosVersion],0
    jne .gsa
    ; External profile has neither a revision nor a BIOS constraint.
    mov byte [firmware+boardOffset+6],0   ; Type 2 version index
    mov rax,'B760M D3'
    mov qword [firmware+productOffset],rax
    mov word [firmware+productOffset+8],'HP'
    mov byte [firmware+productOffset+10],0
    mov [gsaSensor],AUTO_SENSOR
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    call selectChannel
    cmp [channel],2
    jne .gsa
    cmp [sensorRole],ROLE_BOARD_CPU
    jne .gsa
    mov byte [firmware+13],2
    mov byte [firmware+boardOffset+6],3
    mov dword [firmware+productOffset+10],'-cf'
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    call selectChannel
    cmp [channel],2
    jne .gsa
    mov byte [firmware+productOffset+12],'X'
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    call selectChannel
    cmp [channel],-1
    jne .gsa
    mov byte [firmware+9],3
    lea rcx,[firmware]
    mov edx,fixtureSize
    call parseFirmware
    cmp [knownBoard],0
    jne .gsa
    mov [gsaSensor],2
    call selectChannel
    cmp [channel],-1
    jne .gsa
    mov [gsaSource],1
    call selectChannel
    cmp [channel],-1
    jne .gsa
    xor ecx,ecx
    call prepareText
    lea rcx,[nid+NID_TIP]
    lea rdx,[sensorTip]
    call [lstrcmpiW]
    test eax,eax
    jnz .gsa
    mov [gsaSource],0
    call selectChannel
    lea rax,[mockObject]
    mov [services],rax
    mov [inputObject],rax
    mov [jobIndex],2
    mov dword [rsp+88],0
.mock:
    mov eax,[rsp+88]
    mov [mockCase],eax
    call readGsa
    mov ecx,[rsp+88]
    lea rdx,[expectedGsa]
    cmp eax,[rdx+rcx*4]
    jne .gsa
    inc dword [rsp+88]
    cmp dword [rsp+88],gsaCases
    jb .mock
    mov [services],0
    mov [inputObject],0
    mov [jobResult],UNAVAILABLE
    mov [gsaState],2
    mov dword [values+CPU_USAGE],18
    mov dword [values+GPU_TEMP],51
    mov dword [values+GPU_USAGE],20
    call collectGsa
    cmp [failCount],1
    jne .gsa
    cmp dword [values+CPU_USAGE],18
    jne .gsa
    cmp dword [values+GPU_TEMP],51
    jne .gsa
    cmp dword [values+GPU_USAGE],20
    jne .gsa
    mov [failCount],0
    mov [jobRole],ROLE_NONE
    mov [gsaState],2
    mov [jobResult],56
    call [GetTickCount64]
    mov [jobTick],rax
    mov eax,[gsaEpoch]
    dec eax
    mov [jobEpoch],eax
    call collectGsa
    cmp dword [values+CPU_TEMP],UNAVAILABLE
    jne .gsa
    cmp [gsaState],0
    jne .gsa
    ; Current epoch but mismatched role must not acquire a CPU label.
    mov eax,[gsaEpoch]
    mov [jobEpoch],eax
    mov [jobRole],ROLE_UNKNOWN
    mov [gsaState],2
    call collectGsa
    cmp dword [values],UNAVAILABLE
    jne .gsa
    mov [jobRole],ROLE_NONE
    ; A valid reply in the current epoch expires after four intervals.
    mov eax,[gsaEpoch]
    mov [jobEpoch],eax
    mov eax,[interval]
    cmp eax,1000
    jae .age
    mov eax,1000
.age:
    shl eax,2
    inc eax
    sub [jobTick],rax
    mov [gsaStamp],1
    mov dword [values+CPU_TEMP],55
    mov [gsaState],2
    call collectGsa
    cmp dword [values+CPU_TEMP],STALE
    jne .gsa
    cmp [gsaState],0
    jne .gsa
    ; Use an event without a worker to observe submission at the WMI boundary.
    xor ecx,ecx
    xor edx,edx
    xor r8d,r8d
    xor r9d,r9d
    call [CreateEventW]
    test rax,rax
    jz .gsa
    mov [gsaHandle],rax
    mov [gsaWake],rax
    mov [channel],2
    mov [gsaStamp],0
    mov [gsaRetry],0
    mov rax,[gsaNext]
    test rax,rax
    jz .gsa
    dec rax
    mov [lastTick],rax
    mov [failCount],3
    inc [lastTick]
    call pollGsa
    cmp [gsaState],0
    jne .gsa
    dec [lastTick]
    mov [failCount],0
    call pollGsa
    cmp [gsaState],0
    jne .gsa
    inc [lastTick]
    call pollGsa
    mov eax,[enabled+CPU_TEMP]
    cmp eax,[gsaState]
    jne .gsa
    mov rcx,[gsaWake]
    call [CloseHandle]
    mov [gsaHandle],0
    mov [gsaWake],0
    mov [gsaState],0
    mov [channel],-1
    mov dword [rsp+88],16
.size:
    mov ecx,[rsp+88]
    call surface
    test eax,eax
    jz .render
    mov dword [rsp+72],0
.case:
    mov eax,[rsp+72]
    lea rcx,[renderCases]
    mov eax,[rcx+rax*4]
    mov [values+GPU_TEMP],eax
    mov [values+GPU_USAGE],eax
    mov ecx,2
    cmp dword [rsp+72],1
    je .percent
    cmp dword [rsp+72],4
    jne .draw
.percent:
    mov ecx,3
.draw:
    call raster
    lea rcx,[iconInfo]
    call [CreateIconIndirect]
    test rax,rax
    jz .render
    mov rcx,rax
    call [DestroyIcon]
    test eax,eax
    jz .render
    mov ecx,-11
    call [GetStdHandle]
    mov rcx,rax
    mov rdx,[pixels]
    mov r8d,[side]
    imul r8d,r8d
    shl r8d,2
    lea r9,[rsp+64]
    mov qword [rsp+32],0
    call [WriteFile]
    inc dword [rsp+72]
    cmp dword [rsp+72],6
    jb .case
    add dword [rsp+88],4
    cmp dword [rsp+88],32
    jbe .size
    call freeSurface
    call resetSensors
    call sample
    mov ecx,1000
    call [Sleep]
    call sample
    mov ecx,-11
    call [GetStdHandle]
    mov rcx,rax
    lea rdx,[values]
    mov r8d,16
    lea r9,[rsp+64]
    mov qword [rsp+32],0
    call [WriteFile]
    mov ecx,-11
    call [GetStdHandle]
    mov rcx,rax
    lea rdx,[selectedLuid]
    mov r8d,8
    lea r9,[rsp+64]
    mov qword [rsp+32],0
    call [WriteFile]
    ; Disable the thermal adapter independently of the live PDH query.
    mov rax,[pdhQuery]
    mov [rsp+96],rax
    mov eax,[gsaEpoch]
    mov [rsp+88],eax
    mov al,[baseline]
    mov [rsp+80],al
    mov dword [enabled+GPU_TEMP],0
    mov eax,4
    call changeSources
    cmp dword [queryInfo],0
    jne .gpu
    mov rax,[rsp+96]
    cmp [pdhQuery],rax
    jne .gpu
    mov dword [enabled+GPU_USAGE],0
    mov eax,8
    call changeSources
    cmp [pdhQuery],0
    jne .gpu
    mov al,[rsp+80]
    cmp [baseline],al
    jne .cpu
    mov eax,[rsp+88]
    cmp [gsaEpoch],eax
    jne .gsa
    call resetSensors
    xor ecx,ecx
    jmp .exit
.gsa:
    mov ecx,4
    jmp .exit
.render:
    mov ecx,3
    jmp .exit
.cpu:
    mov ecx,1
    jmp .exit
.gpu:
    mov ecx,2
.exit:
    call [ExitProcess]
finish testStart

align 8
; Leaf mock implementing only Release, Get, Put and ExecMethod.
; jobIndex remains 2. mockCase selects the provider response.
mockObject dq mockVtable
mockVtable dq 0,0,mockRelease,0,mockGet,mockPut,18 dup 0,mockExec
mockRelease:
    xor eax,eax
    ret
mockPut:
    cmp word [r9],17
    jne mockFail
    cmp byte [r9+8],2
    jne mockFail
    xor eax,eax
    ret
mockExec:
    cmp [mockCase],5
    je mockFail
    mov rax,[rsp+56]
    mov [rax],rcx
    xor eax,eax
    ret
mockGet:
    lea rax,[gsaReturn]
    cmp rdx,rax
    jne .value
    cmp [mockCase],6
    je .missing
    cmp [mockCase],7
    je mockFail
    cmp [mockCase],10
    jae .boolean
    cmp [mockCase],8
    jae .missing
.boolean:
    mov rax,[rsp+40]
    mov dword [rax],11
    cmp [mockCase],10
    jne .variant
    mov dword [rax],17
.variant:
    mov word [r9],11
    mov word [r9+8],-1
    cmp [mockCase],11
    jne .truth
    mov word [r9],2
.truth:
    cmp [mockCase],1
    jne .ok
    mov word [r9+8],0
    jmp .ok
.missing:
    mov eax,80041002h
    ret
.value:
    cmp [mockCase],9
    je .missing
    mov rax,[rsp+40]
    mov dword [rax],17
    cmp [mockCase],8
    jne .typed
    mov dword [rax],19
.typed:
    mov word [r9],17
    mov eax,[mockCase]
    lea rdx,[mockTemps]
    mov al,[rdx+rax]
    mov [r9+8],al
    cmp [mockCase],4
    jne .ok
    mov word [r9],1
.ok:
    xor eax,eax
    ret
mockFail:
    mov eax,80004005h
    ret
; 0..5: true, false, zero, sentinel, wrong value VT, Exec failure.
; 6..9: missing ReturnValue, other error, wrong value CIM, missing value.
; 10..11: wrong ReturnValue CIM or VT with true bits.
expectedGsa dd 56,5 dup UNAVAILABLE,50,5 dup UNAVAILABLE
gsaCases = ($-expectedGsa)/4
mockTemps db 56,56,0,255,56,0,50,50,50,50,50,50
align 2
sensorTip du 'CPU Temperature: N/A ',0B0h,'C',10,'No verified CPU channel',0
cpuTip du 'CPU Temperature: 37 ',0B0h,'C',10,'Source: Gigabyte ',0B7h,' Sensor 2',0
boardFixture db 0,3,2,0
    dd fixtureSize-8
    db 0,26,0,0,1,2,20 dup 0,'AMI',0
versionOffset = $-boardFixture
    db 'F30',0,0
boardOffset = $-boardFixture
    db 2,15,0,0,1,2,3,8 dup 0,'Gigabyte Technology Co., Ltd.',0
productOffset = $-boardFixture
    db 'Z690 GAMING X DDR4',0,'x.x',0,0
    db 127,4,0,0,0,0
fixtureSize = $-boardFixture
align 8
renderCases dd -1,0,7,82,100,123
oldTimes dq 0,0,0
invalidTimes dq 101,100,50
idleTimes dq 100,100,0
busyTimes dq 0,100,0
saturated dq e0,0,55.0, e1,0,2.0, e0,0,50.0
ignored dq linked,0,99.0, e0,0,7FF8000000000000h, e1,0,101.0, e0,0,-1.0
linked du 'pid_55_luid_0x00000000_0x0000abcd_phys_1_eng_0_engtype_3D',0
newTimes dq 1000000000000000h,2000000000000000h,2000000000000000h
samples dq e0,0,45.1, e1,1,62.0, e0,0,28.2, other,0,99.0, e1,3,95.0
e0 du 'pid_55_luid_0x00000000_0x0000abcd_phys_0_eng_0_engtype_3D',0
e1 du 'pid_4_luid_0x00000000_0x0000ABCD_phys_0_eng_1_engtype_Copy',0
other du 'pid_123_luid_0x00000000_0x0000ABCE_phys_0_eng_0_engtype_3D',0

align 8
schemaMock dq schemaVtable
schemaOutput dq schemaVtable
schemaVtable dq 0,0,mockRelease,schemaId,schemaGet,3 dup 0
    dq schemaBegin,schemaNext,mockRelease,8 dup 0,schemaMethod,5 dup 0,schemaQualifier
schemaMethod:
    mov [r9],rcx
    mov rax,[rsp+40]
    lea rcx,[schemaOutput]
    mov [rax],rcx
    xor eax,eax
    ret
schemaQualifier:
    mov [r8],rcx
    xor eax,eax
    ret
schemaId:
    mov word [r9],3
    mov dword [r9+8],293
    xor eax,eax
    ret
schemaBegin:
    mov dword [mockCase+4],1
    cmp [mockCase],20
    jb .ok
    lea rax,[schemaOutput]
    cmp rcx,rax
    jne .ok
    inc dword [mockCase+4]
    cmp [mockCase],22
    jne .ok
    inc dword [mockCase+4]
.ok:
    xor eax,eax
    ret
schemaNext:
    xor eax,eax
    dec dword [mockCase+4]
    jns .done
    mov eax,40005h
.done:
    ret
schemaGet:
    mov rax,[rsp+40]
    lea r8,[gsaReturn]
    cmp rdx,r8
    mov edx,[mockCase]
    jne .normal
    cmp edx,20
    jne .store
    mov edx,11
    jmp .store
.normal:
    cmp edx,20
    jb .store
    mov edx,17
.store:
    mov [rax],edx
    xor eax,eax
    ret
wrongGuid du 'DEADBEEF-2001-0000-00A0-C90629100001',0
