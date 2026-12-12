#!/usr/bin/env python3
#
# Pack a PDP-11 disk image (e.g. a 2.11BSD RP04/RP06 image, raw 512-byte sectors, as
# simh or the PDP2011 SD card uses) into the compressed ram disk format that
# flashload.vhd unpacks into the Nexys A7 DDR2 at power-up.
#
#   pip install lz4
#   python3 mkramdisk.py rp04.dsk ramdisk.lz4
#   openFPGALoader -b nexys_a7_100 -f -o 0x400000 ramdisk.lz4    (flash, at 4MB)
#
# Format: "PDPZ", u32 size, u32 0, then per block: u32 compressed length + one raw LZ4
# block (4MB uncompressed, independent); a zero length ends it. All little endian.
#
# The ram disk holds 124MB (253952 sectors). The flash has 16MB, and the bitstream uses
# the first ~3.7MB, so the compressed image has to stay under 12MB (at offset 4MB).
#

import struct
import sys

try:
    import lz4.block
except ImportError:
    sys.exit("needs the lz4 module: pip install lz4")

BLOCK = 4 * 1024 * 1024
DISK_BYTES = 253952 * 512
FLASH_ROOM = 16 * 1024 * 1024 - 0x400000


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: mkramdisk.py disk.img out.lz4")
    data = open(sys.argv[1], "rb").read()
    if len(data) > DISK_BYTES:
        trimmed = data[DISK_BYTES:]
        if trimmed.count(0) != len(trimmed):
            sys.exit("image is %d bytes; the ram disk holds %d and the rest is not empty"
                     % (len(data), DISK_BYTES))
        data = data[:DISK_BYTES]
    if len(data) % 512:
        data += bytes(512 - len(data) % 512)
    out = bytearray(b"PDPZ" + struct.pack("<II", len(data), 0))
    for i in range(0, len(data), BLOCK):
        blk = lz4.block.compress(data[i:i + BLOCK], mode="high_compression",
                                 compression=12, store_size=False)
        out += struct.pack("<I", len(blk)) + blk
    out += struct.pack("<I", 0)
    open(sys.argv[2], "wb").write(out)
    print("%s: %d bytes -> %d bytes (%.1f%%)" % (sys.argv[2], len(data), len(out),
                                                 100.0 * len(out) / max(1, len(data))))
    if len(out) > FLASH_ROOM:
        print("warning: does not fit in the flash after the bitstream (%d bytes free)" % FLASH_ROOM)


if __name__ == "__main__":
    main()
