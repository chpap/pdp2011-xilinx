#!/bin/sh
# GHDL simulation of the n4bsd system (top-bsd.vhd) with sim/tb_bsd.vhd.
# Run from n4/, e.g. inside the pdp2011-oss image:
#   docker run --rm -v $PWD/..:/src -w /src/n4 pdp2011-oss sh sim/run-sim.sh 120ms
# kl11.vhd is replaced by hx8k/sim/kl11-sim.vhd (its bit counters overflow their range in
# simulation).
#
# Live VGA screen (the VT is built in and the console goes to it):
#   VGA=-     the picture goes to stdout, the console lines to stderr, so it can be piped
#             straight into the viewer, also out of docker:
#               docker run --rm -e VGA=- -v $PWD/..:/src -w /src/n4 pdp2011-oss \
#                  sh sim/run-sim.sh 120ms | python3 sim/vga_view.py -
#   VGA=path  the picture goes to that file or named pipe, e.g. natively:
#               python3 sim/vga_view.py build-sim/vga.fifo &    (creates the fifo)
#               VGA=build-sim/vga.fifo sh sim/run-sim.sh 120ms
# SW=n sets the switches (sw2..0, default 0 with VGA: console on the VT; 1 without: on
# the usb-uart).
set -e
T=${1:-120ms}
# With VGA=- stdout carries only the picture: everything else goes to stderr.
if [ "$VGA" = "-" ]; then
   exec 3>&1 1>&2
fi
W=build-sim
mkdir -p $W
rm -f $W/work-obj08.cf
FL="--std=08 -fsynopsys --workdir=$W -frelaxed"
for f in ../pdp2011.vhd $(ls ../*.vhd | grep -v -e '/pdp2011.vhd' -e ibv11_e1 -e /kl11.vhd) \
         ../hx8k/sim/kl11-sim.vhd sim/litedram_sim.vhd ddrbus.vhd top-bsd.vhd \
         sim/vga_monitor.vhd sim/tb_bsd.vhd; do
   ghdl -a $FL $f 2> /dev/null || ghdl -a $FL $f
done
ghdl -e $FL tb_bsd
echo "run-sim: simulating $T (console lines and led every 5ms appear as they come)"

FILTER="console|sd:|led|error|failure"
# --line-buffered: grep's output is often a pipe (docker without -t), which would hold
# every line back until the end of the run.
GREP="grep --line-buffered -E"
if [ -z "$VGA" ]; then
   ghdl -r $FL tb_bsd -gsw_init=${SW:-1} --stop-time=$T --ieee-asserts=disable $WAVE 2>&1 | $GREP "$FILTER"
   exit 0
fi

GEN="-ghave_vt=1 -gsw_init=${SW:-0}"
if [ "$VGA" = "-" ]; then
   fifo=$W/vga-stdout.fifo
   rm -f $fifo
   mkfifo $fifo
   cat $fifo >&3 &
   ghdl -r $FL tb_bsd $GEN -gvga_out=$fifo --stop-time=$T --ieee-asserts=disable $WAVE 2>&1 \
      | $GREP "$FILTER" || true
   wait
   rm -f $fifo
else
   [ -e "$VGA" ] || mkfifo "$VGA"
   [ -p "$VGA" ] && echo "run-sim: waiting for the viewer to open $VGA (python3 sim/vga_view.py $VGA)"
   ghdl -r $FL tb_bsd $GEN -gvga_out="$VGA" --stop-time=$T --ieee-asserts=disable $WAVE 2>&1 \
      | $GREP "$FILTER"
fi
