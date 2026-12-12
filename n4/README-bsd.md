# Nexys A7-100T: PDP2011 for 2.11BSD (open toolchain)

This is the smallest PDP2011 that can run 2.11BSD:

* PDP-11/70 CPU (`MODEL=70`) with MMU, split I/D, 22-bit addressing and FP11
* 3840KB main memory in the DDR2, through a LiteDRAM controller (`litedram/`), with a 32KB
  write-through block RAM cache (`ddrbus.vhd`)
* RH70 Massbus controller with an RP06 (`RHTYPE=` for others) on the microSD slot
* KL11 console on the built-in VT100/VT52 terminal (VGA + USB keyboard), or on the USB-UART
* KW11-L line clock, PDP2011 boot ROM (it boots the first disk it finds)

    make -f Makefile.oss SYS=bsd            # -> build-bsd/n4bsd.bit, add DOCKER=1 as for the minimal build
    make -f Makefile.oss SYS=bsd prog

The SD card holds the disk image as raw 512-byte sectors from sector 0, as on the other
PDP2011 boards (for example `dd if=211bsd-rp06.dsk of=/dev/rdiskN bs=1m` on a Mac).

## Board controls

* `sw0` off: console on the VT (VGA + USB keyboard). The USB-UART then shows the DDR2
  calibration log of the LiteDRAM core at 115200 baud.
* `sw0` on: console on the USB-UART, 38400 8N1.
* `sw1`/`sw2`: VT cursor style. CPU RESET button: resets the PDP-11 (the DDR2 is not
  recalibrated).
* LEDs: 15 CPU running, 14 ifetch, 13 PDP-11 in reset, 11 DDR2 ready, 10 DDR2 calibration
  error, 7-4 SD card interface state (0011 = initialising, 0000 = idle).

## DDR2 in the open toolchain

The LiteDRAM core was generated with `litedram/n4ddr2.yml`. It runs the DDR2 at 300MT/s
(75MHz system clock). The calibration runs as firmware on a small CPU inside the core; it
is the bit-serial SERV, because VexRiscv limited the whole design to about 63MHz in
nextpnr-xilinx. Project X-Ray has no SSTL18 support, so the DDR2
pins are LVCMOS18 and the differential clock and DQS are DIFF_SSTL15, which nextpnr builds
as two single-ended outputs. On the board this calibrated with a wide read window and passed
the LiteDRAM memtest. `litedram/ddr2test.v` is that test on its own.

To regenerate the core (needs litex, migen, litedram, pythondata-cpu-serv,
pythondata-software-picolibc, pythondata-software-compiler_rt, and gcc-riscv64-unknown-elf):

    python3 litedram/gen-n4.py litedram/n4ddr2.yml     # litedram.gen, with a 64KB BIOS memtest
    # then copy build/gateware/litedram_core.v and the two .init files into litedram/,
    # change the $readmemh paths to litedram/..., and copy the serv_*.v files that
    # build/gateware/litedram_core.tcl lists into litedram/serv/

## How the PDP-11 bus meets the DDR2

`ddrbus.vhd` makes the CPU clock, like `sdram.vhd` does on the Altera boards. Each cycle is
high for 3 and low for at least 4 cycles of the 75MHz clock (about 10.7MHz). When the CPU or
a DMA master addresses memory, the low half is stretched until the DDR2 access is done, and
read data is held for 3 clocks before the next rising edge. A cache hit costs one extra
clock and a miss about 20.

## Simulation

    docker run --rm -v $PWD/..:/src -w /src/n4 pdp2011-oss sh sim/run-sim.sh 130ms

`sim/tb_bsd.vhd` replaces the LiteDRAM core with a memory model (`sim/litedram_sim.vhd`) and
puts a behavioural SD card on the microSD pins. Its sector 0 is a boot block that prints
`BOOT OK`. A run shows the boot ROM banner and device list, `boot from rp:`, the RH70 reading
sectors 0 and 1 by DMA into DDR2 memory, and the boot block printing from there (about 4 minutes
for 130ms). The console runs at 230400 baud in the testbench to save time.

Changes to the shared sources for this, all without effect on the hardware:

* `rh11.vhd`: `rmclock` and `sdcard_xfer_addr` wrap explicitly instead of overflowing their
  integer range.
* `sdspi.vhd`: `write_done` gets a power-up value of '0'. It was undefined in simulation,
  which stopped every read, while the FPGA powers it up as 0 anyway.
