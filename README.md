# pdp2011-xilinx

PDP2011 (Sytse van Slooten's PDP-11 in VHDL, <https://pdp2011.sytse.net>) with
ports built on fully open-source toolchains.

| Board dir | Board | Toolchain | Notes |
|-----------|-------|-----------|-------|
| `n4/`   | Digilent Nexys A7-100T (xc7a100tcsg324-1) | GHDL + yosys + nextpnr-xilinx (openXC7), Docker | 11/20, 256 KB BRAM, built-in VT100 on VGA, KW11-L, ODT boot ROM. See `n4/README-oss.md`. |
| `hx8k/` | Olimex iCE40HX8K-EVB | GHDL + yosys + nextpnr-ice40 + icestorm | 11/20, 256K x 16 external SRAM, serial console (38400) on PGM1. See `hx8k/README-oss.md`. |

The root `.vhd` files carry small fixes so GHDL can analyse them
(`n4/ghdl-fixes.patch` lists them against upstream).

The board makefiles are named `Makefile.oss` (`make -f Makefile.oss ...`), so
they don't collide with upstream build files.

`n4/n4-clkinv-fix.bit` and `hx8k/build/hx8k.bin` are prebuilt bitstreams.
Build outputs and the nextpnr-xilinx chipdb are not in the repo; the makefiles
regenerate them.

## License

The PDP2011 sources are copyright Sytse van Slooten and are licensed for
personal, non-commercial use only; see `LICENSE.pdp2011`. `LICENSE` (MIT)
does not apply to them.
