#!/usr/bin/env python3
# Test disk for the ram disk simulation: sector 0 holds a tiny boot program that prints
# "BOOT OK" on the console and halts; the rest is a pattern + zeros, to exercise LZ4.
import struct, sys, random
prog = [0o012701, 0o000100,   # mov #100,r1
        0o112100,             # 4: movb (r1)+,r0
        0o001406,             # beq 24
        0o105737, 0o177564,   # 10: tstb @#177564
        0o100375,             # bpl 10
        0o110037, 0o177566,   # movb r0,@#177566
        0o000770,             # br 4
        0o000000]             # 24: halt
img = bytearray(64 * 1024)
img[0:len(prog)*2] = struct.pack("<%dH" % len(prog), *prog)
msg = b"BOOT OK\r\n\0"
img[0o100:0o100+len(msg)] = msg
random.seed(1)
for i in range(4096, 8192):
    img[i] = random.randrange(256) if i % 3 else img[i - 100]
open(sys.argv[1], "wb").write(img)
