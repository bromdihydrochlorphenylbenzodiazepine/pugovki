; Product, SMBIOS revision, BIOS. Zero means no constraint.
boardRows:
    dw z690-boardRows,revisionXX-boardRows,biosF30-boardRows
    dw b760-boardRows,0,0
BOARD_COUNT = ($-boardRows)/6
boardChannels db 2,2
if $-boardChannels <> BOARD_COUNT
    err
end if
z690 db 'z690 gaming x ddr4',0,0
revisionXX db 'x.x',0,0
biosF30 db 'f30',0,0
; External Windows evidence only. Includes the SMBIOS -CF alias.
b760 db 'b760m d3hp',0,'b760m d3hp-cf',0,0
