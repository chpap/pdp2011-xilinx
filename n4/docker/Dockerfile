# openXC7 toolchain (yosys, nextpnr-xilinx, prjxray, prjxray-db) plus GHDL for the VHDL front end,
# plus nextpnr-himbaechel with the xilinx uarch, built from source in /opt/nextpnr.
# Build:  docker build -t pdp2011-oss n4/docker
# The base image is x86_64; on Apple Silicon it runs under emulation (slow, but it works).
FROM regymm/openxc7:latest
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ghdl-mcode make openfpgaloader \
 && rm -rf /var/lib/apt/lists/*

# nextpnr-himbaechel (xilinx). The chip database is not built here: `make chipdb` generates it
# with /opt/nextpnr/himbaechel/uarch/xilinx/gen/xilinx_gen.py and /opt/nextpnr/build/bba/bbasm,
# which must come from the same nextpnr revision as the binary.
ARG NEXTPNR_REV=37888f6a2172f62e36697a886263e3ec82ff42e3
RUN git clone https://github.com/YosysHQ/nextpnr /opt/nextpnr \
 && cd /opt/nextpnr && git checkout $NEXTPNR_REV \
 && git submodule update --init --depth 1 himbaechel/uarch/xilinx/meta \
 && cmake -B build -DARCH=himbaechel -DHIMBAECHEL_UARCH=xilinx -DHIMBAECHEL_XILINX_DEVICES= \
          -DHIMBAECHEL_PRJXRAY_DB=/nextpnr-xilinx/xilinx/external/prjxray-db \
          -DBUILD_GUI=OFF -DBUILD_PYTHON=OFF -DCMAKE_BUILD_TYPE=Release \
 && cmake --build build -j$(nproc) \
 && cmake --install build \
 && find build -name '*.o' -delete
