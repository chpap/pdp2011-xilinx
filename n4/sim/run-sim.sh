#!/bin/sh
# GHDL simulation of the n4bsd system (top-bsd.vhd) with sim/tb_bsd.vhd.
# Run from n4/, e.g. inside the pdp2011-oss image:
#   docker run --rm -v $PWD/..:/src -w /src/n4 pdp2011-oss sh sim/run-sim.sh 120ms
# kl11.vhd is replaced by hx8k/sim/kl11-sim.vhd (its bit counters overflow their range in
# simulation); the VT is left out (have_vt => 0, the vga row counter has the same issue).
set -e
T=${1:-120ms}
W=build-sim
mkdir -p $W
rm -f $W/work-obj08.cf
FL="--std=08 -fsynopsys --workdir=$W -frelaxed"
for f in ../pdp2011.vhd $(ls ../*.vhd | grep -v -e '/pdp2011.vhd' -e ibv11_e1 -e /kl11.vhd) \
         ../hx8k/sim/kl11-sim.vhd sim/litedram_sim.vhd ddrbus.vhd top-bsd.vhd sim/tb_bsd.vhd; do
   ghdl -a $FL $f 2> /dev/null || ghdl -a $FL $f
done
ghdl -e $FL tb_bsd
ghdl -r $FL tb_bsd --stop-time=$T --ieee-asserts=disable $WAVE 2>&1 | grep -E "console|sd:|led|error|failure"
