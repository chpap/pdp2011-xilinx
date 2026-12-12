--
-- Copyright (c) 2008-2025 Sytse van Slooten
--
-- Permission is hereby granted to any person obtaining a copy of these VHDL source files and
-- other language source files and associated documentation files ("the materials") to use
-- these materials solely for personal, non-commercial purposes.
-- You are also granted permission to make changes to the materials, on the condition that this
-- copyright notice is retained unchanged.
--
-- The materials are distributed in the hope that they will be useful, but WITHOUT ANY WARRANTY;
-- without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
--

-- $Revision$

-- Nexys 4 DDR / Nexys A7-100T: the smallest PDP2011 that runs 2.11BSD.
--   cpu: 11/70 by default (mmu, split i/d, 22-bit), with fp11
--   memory: 3840KB in the DDR2 (LiteDRAM core, litedram_core.v), behind a block ram cache
--   disk: RH70 + RP06 (rh_type) on the microSD slot
--   console: KL11 -> built-in VT100/VT52 terminal on VGA + USB keyboard; sw0 = USB-UART
--   KW11-L line clock, pdp2011 boot rom (boots the first disk found)
--
-- With sw0 off, the USB-UART shows the DDR2 calibration log of the LiteDRAM core (115200).

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

use work.pdp2011.all;

entity n4bsd is
   generic(
      modelcode : integer range 0 to 255 := 70;
      have_fp : integer range 0 to 2 := 2;                           -- 2 = fp11 if the model has one
      rh_type : integer range 1 to 7 := 6;                           -- 4 = RP04/05, 6 = RP06
      cache_log2 : integer range 0 to 13 := 12;                      -- 2**n 64-bit lines; 12 = 32KB
      bootrom : integer range 0 to 3 := boot_pdp2011;
      have_vt : integer range 0 to 1 := 1;                           -- 0 = no vt, console on the usb-uart only
      cons_bps : integer range 1200 to 230400 := 38400
   );
   port(
      led : out std_logic_vector(15 downto 0);
      sw : in std_logic_vector(2 downto 0);

      uart_txd : out std_logic;
      uart_rxd : in std_logic;

      ps2_clk : in std_logic;
      ps2_data : in std_logic;

      vga_r : out std_logic_vector(3 downto 0);
      vga_g : out std_logic_vector(3 downto 0);
      vga_b : out std_logic_vector(3 downto 0);
      vga_hs : out std_logic;
      vga_vs : out std_logic;

      sd_reset : out std_logic;                                      -- '0' powers the microSD slot
      sd_sck : out std_logic;
      sd_cmd : out std_logic;                                        -- mosi
      sd_dat0 : in std_logic;                                        -- miso
      sd_dat3 : out std_logic;                                       -- cs

      ddram_a : out std_logic_vector(12 downto 0);
      ddram_ba : out std_logic_vector(2 downto 0);
      ddram_ras_n : out std_logic;
      ddram_cas_n : out std_logic;
      ddram_we_n : out std_logic;
      ddram_cs_n : out std_logic;
      ddram_dm : out std_logic_vector(1 downto 0);
      ddram_dq : inout std_logic_vector(15 downto 0);
      ddram_dqs_p : inout std_logic_vector(1 downto 0);
      ddram_dqs_n : inout std_logic_vector(1 downto 0);
      ddram_clk_p : out std_logic;
      ddram_clk_n : out std_logic;
      ddram_cke : out std_logic;
      ddram_odt : out std_logic;

      clk100mhz : in std_logic;
      cpu_resetn : in std_logic
   );
end n4bsd;

architecture implementation of n4bsd is

component litedram_core is
   port(
      clk : in std_logic;
      rst : in std_logic;
      ddram_a : out std_logic_vector(12 downto 0);
      ddram_ba : out std_logic_vector(2 downto 0);
      ddram_cas_n : out std_logic;
      ddram_cke : out std_logic;
      ddram_clk_n : out std_logic;
      ddram_clk_p : out std_logic;
      ddram_cs_n : out std_logic;
      ddram_dm : out std_logic_vector(1 downto 0);
      ddram_dq : inout std_logic_vector(15 downto 0);
      ddram_dqs_n : inout std_logic_vector(1 downto 0);
      ddram_dqs_p : inout std_logic_vector(1 downto 0);
      ddram_odt : out std_logic;
      ddram_ras_n : out std_logic;
      ddram_reset_n : out std_logic;
      ddram_we_n : out std_logic;
      init_done : out std_logic;
      init_error : out std_logic;
      pll_locked : out std_logic;
      uart_rx : in std_logic;
      uart_tx : out std_logic;
      user_clk : out std_logic;
      user_rst : out std_logic;
      user_port_native_0_cmd_addr : in std_logic_vector(23 downto 0);
      user_port_native_0_cmd_ready : out std_logic;
      user_port_native_0_cmd_valid : in std_logic;
      user_port_native_0_cmd_we : in std_logic;
      user_port_native_0_rdata_data : out std_logic_vector(63 downto 0);
      user_port_native_0_rdata_ready : in std_logic;
      user_port_native_0_rdata_valid : out std_logic;
      user_port_native_0_wdata_data : in std_logic_vector(63 downto 0);
      user_port_native_0_wdata_ready : out std_logic;
      user_port_native_0_wdata_valid : in std_logic;
      user_port_native_0_wdata_we : in std_logic_vector(7 downto 0)
   );
end component;

signal clk50mhz : std_logic := '0';
signal vtclkdiv : unsigned(1 downto 0) := "00";
signal vtclk : std_logic := '0';
signal vtreset : std_logic := '1';
signal vtpor : unsigned(7 downto 0) := (others => '0');

signal sysclk : std_logic;                                           -- litedram user clock, 75MHz
signal sysrst : std_logic;
signal init_done : std_logic;
signal dbg_rdcmd : unsigned(1 downto 0) := "00";
signal dbg_rdata : unsigned(1 downto 0) := "00";
signal init_error : std_logic;
signal pll_locked : std_logic;
signal ldr_uart_tx : std_logic;

signal cpuclk : std_logic;
signal cpureset : std_logic;
signal ext_reset : std_logic;
signal resetn_sync : std_logic_vector(2 downto 0) := "000";

signal addr : std_logic_vector(21 downto 0);
signal dati : std_logic_vector(15 downto 0);
signal dato : std_logic_vector(15 downto 0);
signal control_dati : std_logic;
signal control_dato : std_logic;
signal control_datob : std_logic;
signal mem_match : std_logic;
signal ifetch : std_logic;
signal iwait : std_logic;
signal cons_run : std_logic;

signal cmd_valid, cmd_ready, cmd_we : std_logic;
signal cmd_addr : std_logic_vector(23 downto 0);
signal wdata_valid, wdata_ready : std_logic;
signal wdata_data : std_logic_vector(63 downto 0);
signal wdata_we : std_logic_vector(7 downto 0);
signal rdata_valid, rdata_ready : std_logic;
signal rdata_data : std_logic_vector(63 downto 0);


signal rh_cs, rh_mosi, rh_sclk, rh_miso : std_logic;
signal rh_debug : std_logic_vector(3 downto 0);

signal kl_tx, kl_rx, vt_tx, vt_rx : std_logic;
signal vga_fb, vga_ht : std_logic;
signal vga_bl : std_logic_vector(9 downto 0);

begin

-- 50MHz for the peripherals and vga, 12.5MHz steady clock for the vt's own cpu
   process(clk100mhz)
   begin
      if rising_edge(clk100mhz) then
         clk50mhz <= not clk50mhz;
      end if;
   end process;

   process(clk50mhz)
   begin
      if rising_edge(clk50mhz) then
         vtclkdiv <= vtclkdiv + 1;
         vtclk <= vtclkdiv(1);
      end if;
   end process;

   process(vtclk)
   begin
      if rising_edge(vtclk) then
         if vtpor /= x"ff" then
            vtpor <= vtpor + 1;
            vtreset <= '1';
         else
            vtreset <= '0';
         end if;
      end if;
   end process;

-- ddr2
   ddr: litedram_core port map(
      clk => clk100mhz,
      rst => '0',
      ddram_a => ddram_a,
      ddram_ba => ddram_ba,
      ddram_cas_n => ddram_cas_n,
      ddram_cke => ddram_cke,
      ddram_clk_n => ddram_clk_n,
      ddram_clk_p => ddram_clk_p,
      ddram_cs_n => ddram_cs_n,
      ddram_dm => ddram_dm,
      ddram_dq => ddram_dq,
      ddram_dqs_n => ddram_dqs_n,
      ddram_dqs_p => ddram_dqs_p,
      ddram_odt => ddram_odt,
      ddram_ras_n => ddram_ras_n,
      ddram_reset_n => open,
      ddram_we_n => ddram_we_n,
      init_done => init_done,
      init_error => init_error,
      pll_locked => pll_locked,
      uart_rx => '1',
      uart_tx => ldr_uart_tx,
      user_clk => sysclk,
      user_rst => sysrst,
      user_port_native_0_cmd_addr => cmd_addr,
      user_port_native_0_cmd_ready => cmd_ready,
      user_port_native_0_cmd_valid => cmd_valid,
      user_port_native_0_cmd_we => cmd_we,
      user_port_native_0_rdata_data => rdata_data,
      user_port_native_0_rdata_ready => rdata_ready,
      user_port_native_0_rdata_valid => rdata_valid,
      user_port_native_0_wdata_data => wdata_data,
      user_port_native_0_wdata_ready => wdata_ready,
      user_port_native_0_wdata_valid => wdata_valid,
      user_port_native_0_wdata_we => wdata_we
   );

   process(sysclk)
   begin
      if rising_edge(sysclk) then
         resetn_sync <= resetn_sync(1 downto 0) & cpu_resetn;
      end if;
   end process;
   ext_reset <= not resetn_sync(2);

-- main memory: everything below 17000000; the top 256KB is the i/o page and unibus map window
   mem_match <= '1' when addr(21 downto 18) /= "1111" else '0';

   mem: entity work.ddrbus
   generic map(
      h_cycles => 3,
      l_cycles => 3,
      cache_log2 => cache_log2
   )
   port map(
      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      mem_match => mem_match,
      cpuclk => cpuclk,
      cpureset => cpureset,
      ext_reset => ext_reset,
      cmd_valid => cmd_valid,
      cmd_ready => cmd_ready,
      cmd_we => cmd_we,
      cmd_addr => cmd_addr,
      wdata_valid => wdata_valid,
      wdata_ready => wdata_ready,
      wdata_data => wdata_data,
      wdata_we => wdata_we,
      rdata_valid => rdata_valid,
      rdata_ready => rdata_ready,
      rdata_data => rdata_data,
      init_done => init_done,
      clk => sysclk,
      rst => sysrst
   );

   pdp11: unibus port map(
      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      addr_match => mem_match,

      ifetch => ifetch,
      iwait => iwait,

      have_rh => 1,
      rh_sdcard_cs => rh_cs,
      rh_sdcard_mosi => rh_mosi,
      rh_sdcard_sclk => rh_sclk,
      rh_sdcard_miso => rh_miso,
      rh_sdcard_debug => rh_debug,
      rh_type => rh_type,

      have_kl11 => 1,
      tx0 => kl_tx,
      rx0 => kl_rx,
      kl0_bps => cons_bps,
      kl0_force7bit => 1,

      have_csdr => 1,
      have_kw11l => 1,
      kw11l_hz => 60,

      modelcode => modelcode,
      have_fp => have_fp,
      have_fpa => 0,

      cons_run => cons_run,

      bootrom => bootrom,

      clk => cpuclk,
      clk50mhz => clk50mhz,
      reset => cpureset
   );

-- disk: the microSD slot
   sd_reset <= '0';                                                  -- power the slot
   sd_sck <= rh_sclk;
   sd_cmd <= rh_mosi;
   sd_dat3 <= rh_cs;
   rh_miso <= sd_dat0;

-- console terminal
   vt: if have_vt = 1 generate
   vt0: vt10x port map(
      vga_hsync => vga_hs,
      vga_vsync => vga_vs,
      vga_fb => vga_fb,
      vga_ht => vga_ht,

      tx => vt_tx,
      rx => vt_rx,
      bps => cons_bps,

      ps2k_c => ps2_clk,
      ps2k_d => ps2_data,

      vga_cursor_block => not sw(1),
      vga_cursor_blink => sw(2),
      vga_bl => vga_bl,

      vttype => 100,

      cpuclk => vtclk,
      clk50mhz => clk50mhz,
      reset => vtreset
   );
   end generate;
   novt: if have_vt = 0 generate
      vga_hs <= '1';
      vga_vs <= '1';
      vga_fb <= '0';
      vga_ht <= '0';
      vt_tx <= '1';
      vga_bl <= (others => '0');
   end generate;

-- console routing: vt by default, usb-uart when sw(0) is on; with sw(0) off the
-- usb-uart carries the litedram calibration log
   kl_rx <= uart_rxd when sw(0) = '1' or have_vt = 0 else vt_tx;
   vt_rx <= kl_tx when sw(0) = '0' else '1';
   uart_txd <= kl_tx when sw(0) = '1' or have_vt = 0 else ldr_uart_tx;

   vga_g <= "1111" when vga_fb = '1' else "1000" when vga_ht = '1' else "0000";
   vga_r <= "0000";
   vga_b <= "0000";

   led(15) <= cons_run;
   led(14) <= ifetch;
   led(13) <= cpureset;
   led(12) <= sw(0);
   led(11) <= init_done;
   led(10) <= init_error;
-- DDR2 port debug: 9 cmd_valid, 8 wdata_valid (both live), 3-2 read commands accepted,
-- 1-0 read data returned (both mod 4)
   process(sysclk)
   begin
      if rising_edge(sysclk) then
         if cmd_valid = '1' and cmd_ready = '1' and cmd_we = '0' then
            dbg_rdcmd <= dbg_rdcmd + 1;
         end if;
         if rdata_valid = '1' then
            dbg_rdata <= dbg_rdata + 1;
         end if;
      end if;
   end process;
   led(9) <= cmd_valid;
   led(8) <= wdata_valid;
   led(7 downto 4) <= rh_debug;
   led(3 downto 2) <= std_logic_vector(dbg_rdcmd);
   led(1 downto 0) <= std_logic_vector(dbg_rdata);

end implementation;
