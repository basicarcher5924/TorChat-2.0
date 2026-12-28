#!/usr/bin/env python3
"""checksum.py <file.exe>: write the CheckSum of the PE header, which the Free
Pascal linker and NSIS leave empty."""
import struct, sys
p = sys.argv[1]
d = bytearray(open(p, 'rb').read())
pos = struct.unpack_from('<I', d, 0x3c)[0] + 24 + 64
struct.pack_into('<I', d, pos, 0)
e = bytes(d) + b'\0' * (len(d) % 2)
s = sum(struct.unpack('<%dH' % (len(e) // 2), e))
while s >> 16: s = (s & 0xffff) + (s >> 16)
struct.pack_into('<I', d, pos, s + len(d))
open(p, 'wb').write(d)
