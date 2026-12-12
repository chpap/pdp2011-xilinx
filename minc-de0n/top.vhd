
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

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

use work.pdp2011.all;

entity top is
   port(
      -- console serial port
      rx : in std_logic;
      tx : out std_logic;
      cts : in std_logic;
      rts : out std_logic;
      -- second serial port
      rx1: in std_logic;
      tx1: out std_logic;

      -- sd card
      sdcard_cs : out std_logic;
      sdcard_mosi : out std_logic;
      sdcard_sclk : out std_logic;
      sdcard_miso : in std_logic;

      -- pidp11 console
      panel_xled : out std_logic_vector(5 downto 0);
      panel_col : inout std_logic_vector(11 downto 0);
      panel_row : out std_logic_vector(2 downto 0);

      -- dram
      dram_addr : out std_logic_vector(12 downto 0);
      dram_dq : inout std_logic_vector(15 downto 0);
      dram_ba_1 : out std_logic;
      dram_ba_0 : out std_logic;
      dram_udqm : out std_logic;
      dram_ldqm : out std_logic;
      dram_ras_n : out std_logic;
      dram_cas_n : out std_logic;
      dram_cke : out std_logic;
      dram_clk : out std_logic;
      dram_we_n : out std_logic;
      dram_cs_n : out std_logic;

--       -- pmodda4
--       da4_cs : out std_logic;
--       da4_mosi : out std_logic;
--       da4_sclk : out std_logic;

      -- miodi
      mi0_scl : inout std_logic;
      mi0_sda : inout std_logic;

      -- miodo
      mo0_scl : inout std_logic;
      mo0_sda : inout std_logic;
      mo1_scl : inout std_logic;
      mo1_sda : inout std_logic;
      mo2_scl : inout std_logic;
      mo2_sda : inout std_logic;
      mo3_scl : inout std_logic;
      mo3_sda : inout std_logic;

      -- kw
      mnckw0_st1in : in std_logic;
      mnckw0_st1out : out std_logic;
      mnckw0_st2in : in std_logic;
      mnckw0_st2out : out std_logic;
      mnckw0_clkov : out std_logic;
      mnckw1_st1in : in std_logic;
      mnckw1_st1out : out std_logic;
      mnckw1_st2in : in std_logic;
      mnckw1_st2out : out std_logic;
      mnckw1_clkov : out std_logic;

      -- board peripherals
      adc_cs_n : out std_logic;
      adc_saddr : out std_logic;
      adc_sdat : in std_logic;
      adc_sclk : out std_logic;

      adxl345_scl : inout std_logic;
      adxl345_sda : inout std_logic;
      adxl345_cs : out std_logic;

      sw : in std_logic_vector(3 downto 0);
      greenled : out std_logic_vector(7 downto 0);
      key0 : in std_logic;
      key1 : in std_logic;
      clkin : in std_logic
   );
end top;

architecture implementation of top is

component de0nadxl345 is
   port(
      -- de0n adxl345
      adxl345_scl : inout std_logic;
      adxl345_sda : inout std_logic;
      adxl345_cs : out std_logic;

      adxl345_x0 : out std_logic_vector(7 downto 0);
      adxl345_x1 : out std_logic_vector(7 downto 0);
      adxl345_y0 : out std_logic_vector(7 downto 0);
      adxl345_y1 : out std_logic_vector(7 downto 0);
      adxl345_z0 : out std_logic_vector(7 downto 0);
      adxl345_z1 : out std_logic_vector(7 downto 0);

      reset : in std_logic;
      clk50mhz : in std_logic
   );
end component;

component pll is
   port(
      inclk0 : in std_logic := '0';
      c0 : out std_logic;
      locked : out std_logic
   );
end component;

signal c0 : std_logic;
signal c0_locked : std_logic;

signal reset: std_logic := '1';
signal cpuclk : std_logic := '0';
signal cpureset : std_logic := '1';
signal cpuresetlength : integer range 0 to 63 := 63;

signal addr : std_logic_vector(21 downto 0);
signal dati : std_logic_vector(15 downto 0);
signal dato : std_logic_vector(15 downto 0);
signal control_dati : std_logic;
signal control_dato : std_logic;
signal control_datob : std_logic;
signal ifetch: std_logic;
signal cpu_addr_v : std_logic_vector(15 downto 0);

signal txtx0 : std_logic;
signal rxrx0 : std_logic;
signal txtx1 : std_logic;
signal rxrx1 : std_logic;
signal txtx2 : std_logic;
signal rxrx2 : std_logic;
signal txtx3 : std_logic;
signal rxrx3 : std_logic;

signal ad_start : std_logic;
signal ad_done : std_logic;
signal ad_channel : std_logic_vector(5 downto 0);
signal ad_nxc : std_logic;
signal ad_sample : std_logic_vector(11 downto 0);
signal ad_type : std_logic_vector(3 downto 0);
signal ad_chgbits : std_logic_vector(3 downto 0);
signal ad_wcgbits : std_logic;

signal ch8type : std_logic_vector(3 downto 0);
signal ch12type : std_logic_vector(3 downto 0);
signal ch20type : std_logic_vector(3 downto 0);

signal hg_rh : std_logic_vector(13 downto 0);
signal hg_temp : std_logic_vector(13 downto 0);
signal co_clear : std_logic_vector(15 downto 0);
signal co_red : std_logic_vector(15 downto 0);
signal co_green : std_logic_vector(15 downto 0);
signal co_blue : std_logic_vector(15 downto 0);

signal nv_temp : std_logic_vector(11 downto 0);
signal nv_pressure : std_logic_vector(11 downto 0);
signal nv_pressure_f : std_logic_vector(11 downto 0);

signal da_dac0 : std_logic_vector(11 downto 0);
signal da_dac1 : std_logic_vector(11 downto 0);
signal da_dac2 : std_logic_vector(11 downto 0);
signal da_dac3 : std_logic_vector(11 downto 0);
signal da_dac4 : std_logic_vector(11 downto 0);
signal da_dac5 : std_logic_vector(11 downto 0);
signal da_dac6 : std_logic_vector(11 downto 0);
signal da_dac7 : std_logic_vector(11 downto 0);

signal di0_dir : std_logic_vector(15 downto 0);
signal di0_strobe : std_logic;
signal di0_event : std_logic;
signal di0_reply : std_logic;
signal di0_ie : std_logic;

signal do0_dor : std_logic_vector(15 downto 0);
signal do0_hb_strobe : std_logic;
signal do0_lb_strobe : std_logic;
signal do0_reply : std_logic;
signal do0_ie : std_logic;
signal do1_dor : std_logic_vector(15 downto 0);
signal do1_hb_strobe : std_logic;
signal do1_lb_strobe : std_logic;
signal do1_reply : std_logic;
signal do1_ie : std_logic;
signal do2_dor : std_logic_vector(15 downto 0);
signal do2_hb_strobe : std_logic;
signal do2_lb_strobe : std_logic;
signal do2_reply : std_logic;
signal do2_ie : std_logic;
signal do3_dor : std_logic_vector(15 downto 0);
signal do3_hb_strobe : std_logic;
signal do3_lb_strobe : std_logic;
signal do3_reply : std_logic;
signal do3_ie : std_logic;

signal sddebug : std_logic_vector(3 downto 0);

signal cons_load : std_logic;
signal cons_exa : std_logic;
signal cons_dep : std_logic;
signal cons_cont : std_logic;
signal cons_ena : std_logic;
signal cons_start : std_logic;
signal cons_sw : std_logic_vector(21 downto 0);
signal cons_adss_mode : std_logic_vector(1 downto 0);
signal cons_adss_id : std_logic;
signal cons_adss_cons : std_logic;

signal cons_consphy : std_logic_vector(21 downto 0);
signal cons_progphy : std_logic_vector(21 downto 0);
signal cons_br : std_logic_vector(15 downto 0);
signal cons_shfr : std_logic_vector(15 downto 0);
signal cons_maddr : std_logic_vector(15 downto 0);
signal cons_dr : std_logic_vector(15 downto 0);
signal cons_parh : std_logic;
signal cons_parl : std_logic;

signal cons_adrserr : std_logic;
signal cons_run : std_logic;
signal cons_pause : std_logic;
signal cons_master : std_logic;
signal cons_kernel : std_logic;
signal cons_super : std_logic;
signal cons_user : std_logic;
signal cons_id : std_logic;
signal cons_map16 : std_logic;
signal cons_map18 : std_logic;
signal cons_map22 : std_logic;

signal cons_reset : std_logic;

signal dram_match : std_logic;

begin

   pll0: pll port map(
      inclk0 => clkin,
      locked => c0_locked,
      c0 => c0
   );

   agg8: mncadagg port map(
      ad_channel => ad_channel,
      ad_chgbits => ad_chgbits,
      ad_wcgbits => ad_wcgbits,
      ad_basechannel => 8,
      ad_type => ch8type,
      reset => cpureset,
      clk => cpuclk
   );

   tpg12: mncadtpg port map(
      ad_channel => ad_channel,
      ad_chgbits => ad_chgbits,
      ad_wcgbits => ad_wcgbits,
      ad_basechannel => 12,
      ad_type => ch12type,
      reset => cpureset,
      clk => cpuclk
   );

   agg20: mncadagg port map(
      ad_channel => ad_channel,
      ad_chgbits => ad_chgbits,
      ad_wcgbits => ad_wcgbits,
      ad_basechannel => 20,
      ad_type => ch20type,
      reset => cpureset,
      clk => cpuclk
   );

   adc0: de0nadc port map(
      ad_start => ad_start,
      ad_done => ad_done,
      ad_channel => ad_channel,
      ad_nxc => ad_nxc,
      ad_sample => ad_sample,
      ad_type => ad_type,

      ad_ch8_11 => ch8type,
      ad_ch12_15 => ch12type,
      ad_ch16_19 => ch12type,
      ad_ch20_23 => ch20type,
      ad_ch24_27 => mncad_diff,
      ad_ch32_35 => mncad_diff,
      ad_ch36_39 => mncad_diff,
      ad_ch60_63 => mncad_diff,

      adc_cs_n => adc_cs_n,
      adc_saddr => adc_saddr,
      adc_sdat => adc_sdat,
      adc_sclk => adc_sclk,

      reset => cpureset,
      clk50mhz => clkin
   );

   adxl0: de0nadxl345 port map(
      -- de0n adxl345
      adxl345_scl => adxl345_scl,
      adxl345_sda => adxl345_sda,
      adxl345_cs => adxl345_cs,

      reset => cpureset,
      clk50mhz => clkin
   );

   mi0: miodi port map(
      mi_scl => mi0_scl,
      mi_sda => mi0_sda,
      mi_data => di0_dir,
      mi_strobe => di0_strobe,
      mi_event => di0_event,
      mi_reply => di0_reply,
      mi_ie => di0_ie,
      reset => cpureset,
      clk50mhz => clkin
   );

   mo0: miodo port map(
      mo_scl => mo0_scl,
      mo_sda => mo0_sda,
      mo_data => do0_dor,
      mo_hb => do0_hb_strobe,
      mo_lb => do0_lb_strobe,
      mo_ie => do0_ie,
      mo_reply => do0_reply,
      reset => cpureset,
      clk50mhz => clkin
   );
   mo1: miodo port map(
      mo_scl => mo1_scl,
      mo_sda => mo1_sda,
      mo_data => do1_dor,
      mo_hb => do1_hb_strobe,
      mo_lb => do1_lb_strobe,
      mo_ie => do1_ie,
      mo_reply => do1_reply,
      reset => cpureset,
      clk50mhz => clkin
   );
   mo2: miodo port map(
      mo_scl => mo2_scl,
      mo_sda => mo2_sda,
      mo_data => do2_dor,
      mo_hb => do2_hb_strobe,
      mo_lb => do2_lb_strobe,
      mo_ie => do2_ie,
      mo_reply => do2_reply,
      reset => cpureset,
      clk50mhz => clkin
   );
   mo3: miodo port map(
      mo_scl => mo3_scl,
      mo_sda => mo3_sda,
      mo_data => do3_dor,
      mo_hb => do3_hb_strobe,
      mo_lb => do3_lb_strobe,
      mo_ie => do3_ie,
      mo_reply => do3_reply,
      reset => cpureset,
      clk50mhz => clkin
   );

--   c0 <= clkin;

   pdp11: unibus port map(
      modelcode => 3,
      have_sillies => 0,
      bootrom => boot_minc,
      kw11l_hz => 60,

      have_mncad => 1,
      have_mnckw => 2,
      have_mncaa => 0,
      have_mncdi => 1,
      have_mncdo => 4,
      have_ibv11 => 0,

      mncad0_start => ad_start,
      mncad0_done => ad_done,
      mncad0_channel => ad_channel,
      mncad0_nxc => ad_nxc,
      mncad0_sample => ad_sample,
      mncad0_chtype => ad_type,
      mncad0_chgbits => ad_chgbits,
      mncad0_wcgbits => ad_wcgbits,

      mnckw0_st1in => mnckw0_st1in,
      mnckw0_st1out => mnckw0_st1out,
      mnckw0_st2in => mnckw0_st2in,
      mnckw0_st2out => mnckw0_st2out,
      mnckw0_clkov => mnckw0_clkov,

      mnckw1_st1in => mnckw1_st1in,
      mnckw1_st1out => mnckw1_st1out,
      mnckw1_st2in => mnckw1_st2in,
      mnckw1_st2out => mnckw1_st2out,
      mnckw1_clkov => mnckw1_clkov,

      mncdi0_dir => di0_dir,
      mncdi0_strobe => di0_strobe,
      mncdi0_event => di0_event,
      mncdi0_reply => di0_reply,
      mncdi0_ie => di0_ie,

      mncdo0_dor => do0_dor,
      mncdo0_hb_strobe => do0_hb_strobe,
      mncdo0_lb_strobe => do0_lb_strobe,
      mncdo0_reply => do0_reply,
      mncdo0_ie => do0_ie,
      mncdo1_dor => do1_dor,
      mncdo1_hb_strobe => do1_hb_strobe,
      mncdo1_lb_strobe => do1_lb_strobe,
      mncdo1_reply => do1_reply,
      mncdo1_ie => do1_ie,
      mncdo2_dor => do2_dor,
      mncdo2_hb_strobe => do2_hb_strobe,
      mncdo2_lb_strobe => do2_lb_strobe,
      mncdo2_reply => do2_reply,
      mncdo2_ie => do2_ie,
      mncdo3_dor => do3_dor,
      mncdo3_hb_strobe => do3_hb_strobe,
      mncdo3_lb_strobe => do3_lb_strobe,
      mncdo3_reply => do3_reply,
      mncdo3_ie => do3_ie,

      have_kl11 => 4,                  -- four serial ports
      tx0 => txtx0,                    -- console
      rx0 => rxrx0,
      kl0_bps => 9600,
      kl0_force7bit => 1,
      tx1 => txtx1,                    -- slu0. default 9600/8/n/1
      rx1 => rxrx1,
      kl1_bps => 9600,
      tx2 => txtx2,                    -- slu1, default 1200/8/n/1
      rx2 => rxrx2,
      kl2_bps => 1200,
      tx3 => txtx3,                    -- printer, default 300/8/n/1
      rx3 => rxrx3,
      kl3_bps => 300,

      have_rl => 1,
      rl_sdcard_cs => sdcard_cs,
      rl_sdcard_mosi => sdcard_mosi,
      rl_sdcard_sclk => sdcard_sclk,
      rl_sdcard_miso => sdcard_miso,
      rl_sdcard_debug => sddebug,

      cons_load => cons_load,
      cons_exa => cons_exa,
      cons_dep => cons_dep,
      cons_cont => cons_cont,
      cons_ena => cons_ena,
      cons_start => cons_start,
      cons_sw => cons_sw,
      cons_adss_mode => cons_adss_mode,
      cons_adss_id => cons_adss_id,
      cons_adss_cons => cons_adss_cons,

      cons_consphy => cons_consphy,
		cons_progphy => cons_progphy,
      cons_shfr => cons_shfr,
      cons_maddr => cons_maddr,
      cons_br => cons_br,
      cons_dr => cons_dr,
      cons_parh => cons_parh,
      cons_parl => cons_parl,

      cons_adrserr => cons_adrserr,
      cons_run => cons_run,
      cons_pause => cons_pause,
      cons_master => cons_master,
      cons_kernel => cons_kernel,
      cons_super => cons_super,
      cons_user => cons_user,
      cons_id => cons_id,
      cons_map16 => cons_map16,
      cons_map18 => cons_map18,
      cons_map22 => cons_map22,

      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      addr_match => dram_match,

      ifetch => ifetch,
		cpu_addr_v => cpu_addr_v,
      reset => cpureset,
      clk50mhz => clkin,
      clk => cpuclk
   );

   panel: paneldriver port map(
      panel_xled => panel_xled,
      panel_col => panel_col,
      panel_row => panel_row,

      cons_load => cons_load,
      cons_exa => cons_exa,
      cons_dep => cons_dep,
      cons_cont => cons_cont,
      cons_ena => cons_ena,
      cons_start => cons_start,
      cons_sw => cons_sw,
      cons_adss_mode => cons_adss_mode,
      cons_adss_id => cons_adss_id,
      cons_adss_cons => cons_adss_cons,

      cons_consphy => cons_consphy,
      cons_progphy => cons_progphy,
      cons_shfr => cons_shfr,
      cons_maddr => cons_maddr,
      cons_br => cons_br,
      cons_dr => cons_dr,
      cons_parh => cons_parh,
      cons_parl => cons_parl,

      cons_adrserr => cons_adrserr,
      cons_run => cons_run,
      cons_pause => cons_pause,
      cons_master => cons_master,
      cons_kernel => cons_kernel,
      cons_super => cons_super,
      cons_user => cons_user,
      cons_id => cons_id,
      cons_map16 => cons_map16,
      cons_map18 => cons_map18,
      cons_map22 => cons_map22,

      cons_reset => cons_reset,

		paneltype => 3,

      clkin => cpuclk,
      reset => reset
   );

   sdram0: sdram port map(
      addr => addr,
      dati => dati,
      dato => dato,
      control_dati => control_dati,
      control_dato => control_dato,
      control_datob => control_datob,
      dram_match => dram_match,

      dram_addr => dram_addr,
      dram_dq => dram_dq,
      dram_ba_1 => dram_ba_1,
      dram_ba_0 => dram_ba_0,
      dram_udqm => dram_udqm,
      dram_ldqm => dram_ldqm,
      dram_ras_n => dram_ras_n,
      dram_cas_n => dram_cas_n,
      dram_we_n => dram_we_n,
      dram_cs_n => dram_cs_n,
      dram_cke => dram_cke,
      dram_clk => dram_clk,

      reset => reset,
      ext_reset => cons_reset,
      cpureset => cpureset,
      cpuclk => cpuclk,
      c0 => c0
   );

   tx <= txtx0;
	rxrx0 <= rx;
   tx1 <= txtx1;
   rxrx1 <= rx1;

   greenled <= ifetch & not rxrx0 & not rxrx1 & not txtx1 & sddebug;

--   dram_match <= '1' when addr(21 downto 18) = "0000" else '0';
   dram_match <= '1' when addr(21 downto 18) /= "1111" else '0';

   process(c0)
   begin
      if c0='1' and c0'event then

         if key0 = '1' and c0_locked = '1' then
            reset <= '0';
         else
            if key0 = '0' then
               reset <= '1';
            end if;
         end if;

      end if;
   end process;

end implementation;

