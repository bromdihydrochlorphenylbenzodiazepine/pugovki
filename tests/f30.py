import hashlib, struct, winreg
with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r'HARDWARE\ACPI\SSDT\GBT\GSWApp\00000001') as key:
    table = winreg.EnumValue(key, 0)[1]
assert hashlib.sha256(table).hexdigest() == '728800971f08a2f7c3f68548e59105e06dd246eacc475a239ac8c26351388ee7'
assert sum(table)%256 == 0
assert table[28702:28722] == bytes.fromhex('efbeadde0120000000a0c9062910000042420102')
assert table[41109:41113] == b'WMBB'
assert table[0xac27:0xac35] == bytes.fromhex('93690b2501a45a52434483886a00')
for idx in range(6):
    arg = bytes([idx]) if idx < 2 else bytes([10, idx])
    assert b'_T_0'+arg+b'\xa4FET'+str(idx+1).encode() in table[24338:24453]
assert b'ZRCD\x01\xa0\x0aZRCF\xa4ZRCG' in table[26040:26080]
assert b'SIO0h' in table[26040:26080]
# DS-01 data layout documented at https://github.com/pali/bmfdec
pos = table.index(b'FOMB')
size, target = struct.unpack_from('<II', table, pos+8)
stream = int.from_bytes(table[pos+20:pos+16+size], 'little')
def read(n):
    global stream
    x = stream & ((1<<n)-1)
    stream >>= n
    return x
data = bytearray()
while len(data)<target:
    code = read(2)
    if code in (1,2):
        data.append(read(7) + (128 if code==1 else 0))
        continue
    distance = read(6) if code==0 else (320+read(12) if read(1) else 64+read(8))
    if distance==4415:
        continue
    n = 0
    while not read(1):
        n += 1
        assert n<=8
    for _ in range(1+(1<<n)+read(n)):
        data.append(data[-distance])
assert len(data)==target and data.startswith(b'FOMB')
def wide(s):
    return s.encode('utf-16le')
i=data.index(wide('ZFCGetCurrentTemp'))

assert wide('{DEADBEEF-2001-0000-00A0-C90629100000}') in data[12600:12710]
assert wide('GSA1_ACPIMethod') in data[13032:13064]
method=data[i:i+808]
assert wide('WmiMethodId\0')+struct.pack('<I',293) in method
assert wide('id\0') in method[:220] and wide('in\0') in method[:220]
assert wide('value\0') in method[300:] and wide('out\0') in method[300:]
assert method.count(wide('uint8\0'))==2 and wide('ReturnValue') not in method
print('F30 SSDT checksum, _WDG, WMBB, ZRCD, S0-S5 and embedded BMF passed')
