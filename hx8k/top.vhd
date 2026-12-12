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

-- Olimex iCE40HX8K-EVB (iCE40HX8K-CT256) board, minimal system:
--   cpu + 512KB external sram main memory (K6R4016V1D, 256K x 16, 10ns) + kl11 console + kw11l,
--   console on the built-in vt100/vt52 terminal (vt10x) on the iCE40-IO add-on (vga + ps/2),
--   or on a serial port (have_vt = 0 leaves the vt out and saves about half the chip).
-- BUT1 = reset. BUT2 switches the console between the vt and the serial port (LED2 on = serial).
-- LED1 = cpu running.
--
-- The sram on this board has its UB/LB pins tied low, so byte writes are done as
-- read-modify-write inside one cpu cycle.
--
-- Clocking: everything is made from the 100MHz oscillator with fabric dividers.
-- One cpu cycle is ten 100MHz ticks (cpuclk = 10MHz); the sram is driven from the 100MHz
-- clock at fixed ticks of that cycle, in the same way as the s3b1000 board does it:
--   tick 0       cpuclk rises; the cpu starts to set up addr / control
--   ticks 0..4   cpuclk high
--   tick 4       addr and control are expected to be stable (40ns after the rising edge);
--                a write starts here (oe off)
--   tick 6       byte write: old word latched, merged with the new byte
--   ticks 7..8   we low, data driven
--   tick 7       read: dati latched (the address has been on the pins since about 20ns)
--   tick 9       we high
--   tick 0       next cpuclk edge: the cpu samples dati
--

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

use work.pdp2011.all;

entity hx8k is
   generic(
      modelcode : integer range 0 to 255 := 20;                      -- 20 is the smallest cpu
      bootrom : integer range 0 to 3 := boot_odt;                    -- boot_odt, boot_pdp2011
      have_vt : integer range 0 to 1 := 0;                           -- 1: built-in vt100 on vga + ps/2 (too big for the hx8k); 0: serial console
      have_kw11l : integer range 0 to 1 := 1;
      cons_bps : integer range 1200 to 230400 := 38400;              -- kl11 <-> vt / serial speed
      por_bits : integer range 2 to 16 := 16                         -- power-on reset length, 2**n cpu cycles (short for simulation)
   );
   port(
      led1 : out std_logic;
      led2 : out std_logic;
      but1 : in std_logic;                                           -- active low
      but2 : in std_logic;                                           -- active low

      uart_txd : out std_logic;                                      -- fpga -> serial adapter
      uart_rxd : in std_logic;                                       -- serial adapter -> fpga

      ps2_clk : in std_logic;
      ps2_data : in std_logic;

      vga_r : out std_logic_vector(2 downto 0);
      vga_g : out std_logic_vector(2 downto 0);
      vga_b : out std_logic_vector(2 downto 0);
      vga_hs : out std_logic;
      vga_vs : out std_logic;

      sram_addr : out std_logic_vector(17 downto 0);
      sram_data : inout std_logic_vector(15 downto 0);
      sram_cs_n : out std_logic;
      sram_oe_n : out std_logic;
      sram_we_n : out std_logic;

      clk100mhz : in std_logic
   );
end hx8k;

architecture implementation of hx8k is

constant ncycle : integer := 10;                                     -- 100MHz ticks per cpu cycle

signal clk50mhz : std_logic := '0';
signal tick : integer range 0 to ncycle - 1 := 0;
signal cpuclk : std_logic := '0';

signal por_count : unsigned(por_bits - 1 downto 0) := (others => '0');
signal reset : std_logic := '1';
signal but1_sync : std_logic_vector(1 downto 0) := "11";
signal but2_sync : std_logic_vector(2 downto 0) := "111";
signal debounce : unsigned(15 downto 0) := (others => '0');
signal cons_serial : std_logic := '0';

signal addr : std_logic_vector(21 downto 0);
signal dati : std_logic_vector(15 downto 0) := (others => '0');
signal dato : std_logic_vector(15 downto 0);
signal control_dati : std_logic;
signal control_dato : std_logic;
signal control_datob : std_logic;
signal ram_match : std_logic;

signal sram_dout : std_logic_vector(15 downto 0) := (others => '0');
signal sram_drive : std_logic := '0';
signal sram_we_q : std_logic := '1';
signal sram_oe_q : std_logic := '0';
signal wr_active : std_logic := '0';

signal ifetch : std_logic;
signal iwait : std_logic;
signal cons_run : std_logic;

signal kl_tx : std_logic;
signal kl_rx : std_logic;
signal vt_tx : std_logic := '1';
signal vt_rx : std_logic;

signal vga_fb : std_logic := '0';
signal vga_ht : std_logic := '0';
signal vga_hsync : std_logic := '1';
signal vga_vsync : std_logic := '1';

begin

-- clocks: 100MHz in; 50MHz for vga timing and the uarts; 10MHz for the cpu(s)
   process(clk100mhz)
   begin
      if rising_edge(clk100mhz) then
         clk50mhz <= not clk50mhz;
         if tick = ncycle - 1 then
            tick <= 0;
         else
            tick <= tick + 1;
         end if;
         -- cpuclk is high during ticks 0..4 (registered, so assign one tick early)
         if tick = ncycle - 1 or tick < 4 then
            cpuclk <= '1';
         else
            cpuclk <= '0';
         end if;
      end if;
   end process;

-- reset: power-on, plus BUT1 (active low)
   process(cpuclk)
   begin
      if rising_edge(cpuclk) then
         but1_sync <= but1_sync(0) & but1;
         if but1_sync(1) = '0' then
            por_count <= (others => '0');
            reset <= '1';
         elsif por_count /= (por_count'range => '1') then
            por_count <= por_count + 1;
            reset <= '1';
         else
            reset <= '0';
         end if;

         -- BUT2: toggle the console between vt and serial port
         but2_sync <= but2_sync(1 downto 0) & but2;
         if debounce /= 0 then
            debounce <= debounce - 1;
         elsif but2_sync(2) = '1' and but2_sync(1) = '0' then
            debounce <= (others => '1');
            cons_serial <= not cons_serial;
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

-- main memory: the whole 512KB sram, never the i/o page
   ram_match <= '1' when addr(21 downto 19) = "000" else '0';

   sram_addr <= addr(18 downto 1);
   sram_cs_n <= '0';
   sram_oe_n <= sram_oe_q;
   sram_we_n <= sram_we_q;
   sram_data <= sram_dout when sram_drive = '1' else (others => 'Z');

   process(clk100mhz)
   begin
      if rising_edge(clk100mhz) then
         case tick is
            when 4 =>
               if ram_match = '1' and control_dato = '1' then
                  wr_active <= '1';
                  if control_datob = '0' then
                     sram_oe_q <= '1';                               -- word write: no need for the old data
                  end if;
               end if;

            when 6 =>
               if wr_active = '1' then
                  sram_oe_q <= '1';
                  if control_datob = '0' then
                     sram_dout <= dato;
                  elsif addr(0) = '0' then
                     sram_dout <= sram_data(15 downto 8) & dato(7 downto 0);
                  else
                     sram_dout <= dato(15 downto 8) & sram_data(7 downto 0);
                  end if;
               end if;

            when 7 =>
               if wr_active = '1' then
                  sram_drive <= '1';
                  sram_we_q <= '0';
               else
                  dati <= sram_data;                                 -- read: 30ns before the cpu samples it
               end if;

            when 9 =>
               sram_we_q <= '1';

            when 0 =>
               wr_active <= '0';
               sram_drive <= '0';
               sram_oe_q <= '0';

            when others =>
               null;
         end case;
      end if;
   end process;

-- console
   with_vt: if have_vt = 1 generate
      vt0: vt10x port map(
         vga_hsync => vga_hsync,
         vga_vsync => vga_vsync,
         vga_fb => vga_fb,
         vga_ht => vga_ht,

         tx => vt_tx,
         rx => vt_rx,
         bps => cons_bps,

         ps2k_c => ps2_clk,
         ps2k_d => ps2_data,

         vga_cursor_block => '1',
         vga_cursor_blink => '0',

         vttype => 100,

         cpuclk => cpuclk,
         clk50mhz => clk50mhz,
         reset => reset
      );
   end generate;

   kl_rx <= uart_rxd when cons_serial = '1' or have_vt = 0 else vt_tx;
   vt_rx <= kl_tx when cons_serial = '0' else '1';
   uart_txd <= kl_tx when cons_serial = '1' or have_vt = 0 else '1';

-- green screen
   vga_hs <= vga_hsync;
   vga_vs <= vga_vsync;
   vga_g <= "111" when vga_fb = '1' else "100" when vga_ht = '1' else "000";
   vga_r <= "000";
   vga_b <= "000";

   led1 <= cons_run;
   led2 <= '1' when cons_serial = '1' or have_vt = 0 else '0';

end implementation;
