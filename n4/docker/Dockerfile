# openXC7 toolchain (yosys, nextpnr-xilinx, prjxray, prjxray-db) plus GHDL for the VHDL front end.
# Build:  docker build -t pdp2011-oss n4/docker
# The base image is x86_64; on Apple Silicon it runs under emulation (slow, but it works).
FROM regymm/openxc7:latest
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ghdl-mcode make openfpgaloader \
 && rm -rf /var/lib/apt/lists/*
