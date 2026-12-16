// vt52_term -- the VT52 terminal (ext/vt52, chpap/vt52-fpga) as the PDP-11's
// console on the Nexys A7, instantiated from n4/top.vhd.
//
// Like ext/vt52/boards/nexys_a7/nexys_a7.v, but the serial line goes to the
// PDP-11's KL11 instead of the USB-UART:
//   - its own MMCM makes the 27.647 MHz vt52_sync clock from the 100 MHz oscillator
//   - serial: S1 = 3 (full duplex, transmit follows S2), S2 = G (9600 baud),
//     S3 = 0 (8 data bits, no parity); the KL11 must run at 9600 baud
//   - rxd / txd are TTL levels, idle high (mark), like the KL11's rx/tx
//   - PS/2 keyboard on the USB-HID port, VGA through the line doubler,
//     white text on black, 4 bits per colour
//
// ROM image paths are relative to the directory yosys runs in (n4/); the hex
// files are made by `make -C ../ext/vt52 roms/.stamp` (Makefile.oss does this).

module vt52_term #(
  parameter ROM_E29 = "../ext/vt52/roms/23-124a9.hex",
  parameter ROM_E26 = "../ext/vt52/roms/23-125a9.hex",
  parameter ROM_E37 = "../ext/vt52/roms/23-126a9.hex",
  parameter ROM_E21 = "../ext/vt52/roms/23-127a9.hex",
  parameter ROM_CG  = "../ext/vt52/roms/23-002b4.hex"
) (
  input  wire       clk100mhz,
  input  wire       rxd,          // from the KL11 tx (idle high)
  output wire       txd,          // to the KL11 rx (idle high)
  input  wire       ps2_clk,
  input  wire       ps2_data,
  output wire [3:0] vga_r,
  output wire [3:0] vga_g,
  output wire [3:0] vga_b,
  output wire       vga_hs,
  output wire       vga_vs,
  output wire       bell          // high while the bell sounds
);

  // ---------------------------------------------------------------- clock
  wire clk, mmcm_locked;                // 27.647 MHz
  vt52_mmcm MMCM (.clk_in(clk100mhz), .clk_out(clk), .locked(mmcm_locked));

  // ---------------------------------------------------------------- serial in
  // The KL11 transmitter runs on the PDP-11's clocks: two flip-flops into this domain.
  reg [1:0] rxd_s = 2'b11;
  always @(posedge clk) rxd_s <= {rxd_s[0], rxd};

  // ---------------------------------------------------------------- VT52
  wire sync_l, h_fly_h, vert_h, vid_z_h, bell_l;
  wire ps2c = ps2_clk;
  wire ps2d = ps2_data;

  vt52_sync #(
    .S1(3),                             // full duplex, transmit rate follows S2
    .S2(7),                             // G = 9600 baud
    .S3(0),                             // 8 bits, no parity
    .ROM_E29(ROM_E29),
    .ROM_E26(ROM_E26),
    .ROM_E37(ROM_E37),
    .ROM_E21(ROM_E21),
    .ROM_CG (ROM_CG)
  ) VT52 (
    .CLK(clk),
    // J3
    .DIS_OSC_L(1'b1),                   // oscillator enabled
    .EXT_H(1'b1),
    .R_INIT_H(1'b0),                    // no remote init
    // J1 / J6: timing and video
    .B_OSC_A(), .TE(), .TF(), .TW(), .TG(), .TH(), .TJ(), .T2H(),
    .EN_CYCLE_L(), .HORIZ_L(), .SYNC_L(sync_l), .H_FLY_H(h_fly_h), .VERT_H(vert_h), .TSC_L(),
    .AUTO_INC_X_H(), .VSR_LD_H(), .CURSOR_LD_H(), .HZ60_J(), .INIT_L(), .VID_Z_H(vid_z_h),
    .CD(),
    // jump conditions: no copier / printer flags
    .CSF_L(1'b1), .CCF_L(1'b1), .COP_L(1'b1), .KEY_UP_H(1'b1),      // KEY_UP_H unused with KB = 1
    // printer port, bell
    .C_LD_L(), .CEN_L(), .GRAPHIC_L(), .BELL_L(bell_l),
    // internal buses and test points
    .AC(), .DI(), .DO(), .B(), .X(), .Y(), .X8(), .MODE1_L(), .FLAG_L(),
    .DP2_LD_RAM_L(), .DP3_CURSOR_H(), .DP1_B_CURSOR_H(),
    .UR(), .UT(), .EOC(), .KEY_CLICK_L(),
    .A(), .D(), .E(), .F(), .G(), .H(), .BB(), .BC(),
    // J4: serial line (REC DATA H low = mark, TRANS DATA L high = mark)
    .REC_DATA_H(~rxd_s[1]), .TRANS_DATA_L(txd),
    .OFF_LINE_L(1'b1),                  // always on-line
    // J5: keyboard (the keyboard sheet adds its BREAK key)
    .CTRL_KEY_L(1'b1), .BRK_KEY_L(1'b1),
    .PS2_CLK(ps2c), .PS2_DATA(ps2d),
    // test points
    .PC(), .LD_PC_L(), .PC_CLK_L()
  );

  assign bell = ~bell_l;

  // ---------------------------------------------------------------- VGA
  wire vga_vid;
  vga_doubler DBL (
    .CLK(clk), .VID(vid_z_h), .SYNC_L(sync_l), .VERT_H(vert_h), .H_FLY_H(h_fly_h),
    .VGA_VID(vga_vid), .VGA_HS(vga_hs), .VGA_VS(vga_vs)
  );
  assign vga_r = {4{vga_vid}};
  assign vga_g = {4{vga_vid}};
  assign vga_b = {4{vga_vid}};
endmodule
