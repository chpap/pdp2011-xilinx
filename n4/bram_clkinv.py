#!/usr/bin/env python3
#
# Absorb clock inverters into Xilinx block rams.
#
# PDP2011 clocks its block rams on "not cpuclk". yosys leaves that inversion as a
# LUT (INV cell) in the fabric, so each RAMB clock pin is fed through general
# routing, a few ns later than the global cpuclk that the rest of the design uses.
# nextpnr-xilinx does not check hold time, so values launched on the falling
# edge of cpuclk can change before the late block ram clock arrives, and the
# rams then latch wrong addresses and data. Vivado avoids this by using the
# block ram's own clock inversion (IS_CLKARDCLK_INVERTED etc.); this script
# does the same on the yosys json netlist, before nextpnr-xilinx reads it:
# every RAMB18E1/RAMB36E1 clock pin driven by an INV gets the INV's input
# (the global clock) and the matching IS_<pin>_INVERTED parameter set to 1.
#
# usage: bram_clkinv.py in.json out.json
#

import json
import sys

CLKPINS = ("CLKARDCLK", "CLKBWRCLK")


def main(src, dst):
    with open(src) as f:
        d = json.load(f)

    total = 0
    for modname, mod in d["modules"].items():
        cells = mod.get("cells", {})
        inv_in = {}                                        # INV output bit -> INV input bit
        for name, c in cells.items():
            if c["type"] == "INV":
                inv_in[c["connections"]["O"][0]] = (name, c["connections"]["I"][0])

        users = {}                                         # bit -> number of cell input pins using it
        for name, c in cells.items():
            for p, bits in c["connections"].items():
                if c.get("port_directions", {}).get(p) == "input":
                    for b in bits:
                        users[b] = users.get(b, 0) + 1

        for pinfo in mod.get("ports", {}).values():           # module outputs count as users too
            for b in pinfo["bits"]:
                users[b] = users.get(b, 0) + 1

        fixed = 0
        for name, c in cells.items():
            if c["type"] not in ("RAMB18E1", "RAMB36E1"):
                continue
            for p in CLKPINS:
                bits = c["connections"].get(p)
                if not bits or isinstance(bits[0], str) or bits[0] not in inv_in:
                    continue
                key = "IS_" + p + "_INVERTED"
                cur = int(str(c["parameters"].get(key, "0")), 2) if str(c["parameters"].get(key, "0")).strip("01") == "" else 0
                invname, src_bit = inv_in[bits[0]]
                users[bits[0]] -= 1
                c["connections"][p] = [src_bit]
                users[src_bit] = users.get(src_bit, 0) + 1
                c["parameters"][key] = "1" if not cur else "0"
                fixed += 1

        # drop inverters that no longer drive anything
        for obit, (invname, ibit) in list(inv_in.items()):
            if users.get(obit, 0) == 0 and invname in cells:
                del cells[invname]
        total += fixed
        if fixed:
            print("bram_clkinv: %s: %d block ram clock pins now use the built-in inversion" % (modname, fixed))

    with open(dst, "w") as f:
        json.dump(d, f)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: bram_clkinv.py in.json out.json")
    main(sys.argv[1], sys.argv[2])
