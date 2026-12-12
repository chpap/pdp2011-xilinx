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

-- Nexys 4 DDR / Nexys A7 (xc7a100t) board, minimal system:
--   cpu + block ram main memory + kl11 console + kw11l line clock,
--   with the console kl11 wired to the built-in vt100/vt52 terminal (vt10x)
--   on the vga output and the usb-hid (ps/2) keyboard port.
-- No disks, no ethernet, no external ram. The default boot rom is the m9312 odt console.
-- sw(0) = '1' routes the console kl11 to the usb-uart instead of the vt (debug aid).
-- sw(1) = vt cursor underline, sw(2) = vt cursor blink.
-- Written to be portable: no vendor primitives, so the same top can be reused for other boards.

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

use work.pdp2011.all;

entity n4 is
   generic(
      modelcode : integer range 0 to 255 := 20;                      -- 20 is the smallest cpu; 34, 45, 70 etc. also work
      ram_words_log2 : integer range 10 to 20 := 17;                 -- main memory = 2**n words; 17 = 256KB block ram
      bootrom : integer range 0 to 3 := boot_odt;                    -- boot_odt, boot_pdp2011
      have_kw11l : integer range 0 to 1 := 1;                        -- line clock; cheap, and most software wants it
      cons_bps : integer range 1200 to 38400 := 38400                -- kl11 <-> vt speed
   );
   port(
      led : out std_logic_vector(15 downto 0);
      sw : in std_logic_vector(2 downto 0);

      uart_txd : out std_logic;                                      -- fpga -> usb-uart (UART_RXD_OUT on the schematic)
      uart_rxd : in std_logic;                                       -- usb-uart -> fpga (UART_TXD_IN)

      ps2_clk : in std_logic;
      ps2_data : in std_logic;

      vga_r : out std_logic_vector(3 downto 0);
      vga_g : out std_logic_vector(3 downto 0);
      vga_b : out std_logic_vector(3 downto 0);
      vga_hs : out std_logic;
      vga_vs : out std_logic;

      clk100mhz : in std_logic;
      cpu_resetn : in std_logic
   );
end n4;

architecture implementation of n4 is

signal clk50mhz : std_logic := '0';
signal clkdiv : unsigned(1 downto 0) := "00";
signal cpuclk : std_logic := '0';
signal nclk : std_logic;

signal por_count : unsigned(15 downto 0) := (others => '0');
signal reset : std_logic := '1';
signal resetn_sync : std_logic_vector(1 downto 0) := "00";

signal addr : std_logic_vector(21 downto 0);
signal dati : std_logic_vector(15 downto 0);
signal dato : std_logic_vector(15 downto 0);
signal control_dati : std_logic;
signal control_dato : std_logic;
signal control_datob : std_logic;
signal ram_match : std_logic;

signal ifetch : std_logic;
signal iwait : std_logic;
signal cons_run : std_logic;

signal kl_tx : std_logic;
signal kl_rx : std_logic;
signal vt_tx : std_logic;
signal vt_rx : std_logic;

signal vga_fb : std_logic;
signal vga_ht : std_logic;
signal vga_bl : std_logic_vector(9 downto 0);

begin

-- clocks: 100MHz in, 50MHz for vga timing and uarts, 12.5MHz for both cpus
   process(clk100mhz)
   begin
      if rising_edge(clk100mhz) then
         clk50mhz <= not clk50mhz;
      end if;
   end process;

   process(clk50mhz)
   begin
      if rising_edge(clk50mhz) then
         clkdiv <= clkdiv + 1;
         cpuclk <= clkdiv(1);
      end if;
   end process;
   nclk <= not cpuclk;

-- reset: power-on, plus the cpu reset button (active low)
   process(cpuclk)
   begin
      if rising_edge(cpuclk) then
         resetn_sync <= resetn_sync(0) & cpu_resetn;
         if resetn_sync(1) = '0' then
            por_count <= (others => '0');
            reset <= '1';
         elsif por_count /= x"ffff" then
            por_count <= por_count + 1;
            reset <= '1';
         else
            reset <= '0';
         end if;
      end if;
   end process;

   pdp11: unibus port map(
      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      addr_match => ram_match,

      ifetch => ifetch,
      iwait => iwait,

      have_kl11 => 1,
      tx0 => kl_tx,
      rx0 => kl_rx,
      kl0_bps => cons_bps,
      kl0_force7bit => 1,

      have_csdr => 0,
      have_kw11l => have_kw11l,
      kw11l_hz => 60,

      modelcode => modelcode,
      have_fp => 0,
      have_fpa => 0,

      cons_run => cons_run,

      bootrom => bootrom,

      clk => cpuclk,
      clk50mhz => clk50mhz,
      reset => reset
   );

   ram0: entity work.ram
   generic map(
      ram_words_log2 => ram_words_log2
   )
   port map(
      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      addr_match => ram_match,
      clk => nclk
   );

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

      cpuclk => cpuclk,
      clk50mhz => clk50mhz,
      reset => reset
   );

-- console routing: vt by default, usb-uart when sw(0) is on
   kl_rx <= uart_rxd when sw(0) = '1' else vt_tx;
   vt_rx <= kl_tx when sw(0) = '0' else '1';
   uart_txd <= kl_tx when sw(0) = '1' else '1';

-- green screen
   vga_g <= "1111" when vga_fb = '1' else "1000" when vga_ht = '1' else "0000";
   vga_r <= "0000";
   vga_b <= "0000";

   led(15) <= cons_run;
   led(14) <= iwait;
   led(13) <= reset;
   led(12) <= sw(0);
   led(11 downto 10) <= "00";
   led(9 downto 0) <= vga_bl;

end implementation;
