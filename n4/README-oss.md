# Nexys 4 DDR / Nexys A7-100T, open toolchain build

Minimal PDP2011 system:

* CPU (default PDP-11/20, `MODEL=` to change), no FPU
* 256KB main memory in block RAM (`RAMBITS=` sets 2**n words); the A7 has DDR2, not the Nexys 3/4 PSRAM, so no external RAM is used
* KL11 console (9600 8N1) wired to the VT52 terminal from the `ext/vt52` submodule ([chpap/vt52-fpga](https://github.com/chpap/vt52-fpga), Verilog, wrapped by `vt52_term.v`) on VGA, keyboard on the USB-HID (PS/2) port. It replaces PDP2011's built-in `vt10x`. Before the first build: `git submodule update --init` and `make -C ../ext/vt52 roms/.stamp` (fetches the VT52 ROM dumps; Makefile.oss also does this when they are missing)
* KW11-L line clock
* M9312 ODT boot ROM (`BOOTROM=1` for the pdp2011 disk boot ROM, which has nothing to boot here)
* no disks, no ethernet, no CSDR

Board controls: CPU RESET button resets, `sw0` on routes the console to the USB-UART at 9600 8N1 instead of the VT52. `led11` = VT52 bell. `led15` = CPU running, `led14` = wait, `led13` = reset.

## Build

Tools: GHDL (4.x, synthesis enabled), yosys, nextpnr-himbaechel built with the xilinx uarch (or nextpnr-xilinx with `PNR=xilinx`), prjxray (fasm2frames), xc7frames2bit, prjxray-db.
The easiest way to get all of them is the openXC7 docker image plus GHDL:

    docker build -t pdp2011-oss n4/docker
    cd n4
    make -f Makefile.oss DOCKER=1   # first run also builds chipdb/chipdb-xc7a100t.bin (under a minute, ~40MB)
    make -f Makefile.oss prog       # openFPGALoader -b nexys_a7_100 build/n4.bit (SRAM, not flash)

Renaming `Makefile.oss` to `Makefile` lets you drop the `-f`. With the tools installed natively, leave out `DOCKER=1` and point `NEXTPNR_XILINX_DIR`, `PRJXRAY_DB_DIR` and the tool variables at your install.

Flow: `ghdl --synth --out=verilog` -> `yosys synth_xilinx -flatten -abc9` -> `nextpnr-himbaechel` -> `fasm2frames` -> `xc7frames2bit`.
With `PNR=xilinx` the place and route step is `bram_clkinv.py` + `nextpnr-xilinx` instead (chipdb `chipdb/xc7a100tcsg324-1.bin`, ~150MB).

### nextpnr-himbaechel and its chip database

`docker/Dockerfile` builds nextpnr-himbaechel from a pinned nextpnr revision into `/opt/nextpnr`. Natively:

    git clone https://github.com/YosysHQ/nextpnr /opt/nextpnr && cd /opt/nextpnr
    git submodule update --init himbaechel/uarch/xilinx/meta
    cmake -B build -DARCH=himbaechel -DHIMBAECHEL_UARCH=xilinx -DHIMBAECHEL_XILINX_DEVICES= \
          -DHIMBAECHEL_PRJXRAY_DB=/opt/openxc7/lib/external/prjxray-db -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j && sudo cmake --install build

`make chipdb` then runs `himbaechel/uarch/xilinx/gen/xilinx_gen.py` and `build/bba/bbasm` from that tree, so the chip database always matches the nextpnr binary (set `NEXTPNR_SRC` if the tree is elsewhere). Rebuild it (`rm -rf chipdb`) after updating nextpnr.
The GHDL step goes through Verilog rather than the yosys ghdl plugin, so any yosys build works.

## Changes needed in the shared sources for GHDL synthesis

All are behaviour-neutral for Vivado/Quartus builds (see `ghdl-fixes.patch`):

* `cpu.vhd`: `psw`/`r7` no longer initialised from the `init_psw`/`init_r7` ports (they are loaded on reset anyway); the base ALU process defaults its `result` variables, and the `tstset`/`wrtlck` case uses `others` instead of a separate `others => null` (both were latches).
* `cpuregs.vhd`: `regs(conv_integer(0))` -> `regs(0)` (GHDL evaluated the literal wrongly).
* `unibus.vhd`: `have_oddabort` signal range matches the MMU port (0 to 255).
* `vt.vhd`, `pdp2011.vhd`, `xu.vhd`: baud-rate port ranges 1200..230400 -> 300..230400, to match the KL11 port (GHDL requires equal integer port subtypes).
* `xu28m.vhd`: missing `when others` in a std_logic case.

## Notes

* Utilisation: about 5.3k LUTs, 1.6k FFs, 67 RAMB36 + 4 RAMB18 (49% of the block RAM, almost all of it main memory).
* PDP2011 clocks its block rams on `not cpuclk`. yosys builds that inverter as a LUT, so the RAM clocks arrive late through general routing, and nextpnr-xilinx does not check hold time; the first hardware build showed garbage on the VT screen. `bram_clkinv.py` rewrites the yosys netlist to use the RAMB18/36 built-in clock inversion instead (what Vivado does). nextpnr-himbaechel does the same folding in its packer, so the script only runs with `PNR=xilinx`.
* nextpnr-xilinx cannot route cascaded RAMB36s (not retested with himbaechel), so `ram.vhd` builds memory from 4K x 8 banks.
* Clocks are made with fabric dividers (100 -> 50 -> 12.5MHz), no MMCM. nextpnr reports ~50MHz max for the CPU clock.
* `top.vhd.n3b-draft` and `n4.xdc.n3b-draft` are the previous Nexys 3 based draft, kept for reference.
