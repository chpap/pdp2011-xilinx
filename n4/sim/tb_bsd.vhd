--
-- Testbench for the n4bsd ram disk build: flash (with an LZ4 test image) -> flashload ->
-- DDR2 (simulated litedram) -> sdemu -> rh11 -> pdp2011 boot rom -> boot block runs
-- from DDR2 main memory and prints on the console (sw0 on: KL11 on the uart pins).
--
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.startupe2_sim_pkg.all;
use work.flash_image_pkg.all;

entity tb_bsd is
end tb_bsd;

architecture sim of tb_bsd is
   signal clk : std_logic := '0';
   signal resetn : std_logic := '1';
   signal led : std_logic_vector(15 downto 0);
   signal sw : std_logic_vector(2 downto 0) := "001";
   signal txd : std_logic;
   signal qspi_cs : std_logic;
   signal qspi_dq : std_logic_vector(3 downto 0);
   signal ddram_dq : std_logic_vector(15 downto 0);
   signal ddram_dqs_p, ddram_dqs_n : std_logic_vector(1 downto 0);
   constant offset : integer := 16#400000#;
   constant bit_time : time := 1 sec / 38400;
begin
   clk <= not clk after 5 ns;

   dut: entity work.n4bsd
   generic map(ramdisk => 1, rh_type => 4, have_vt => 0)
   port map(
      led => led, sw => sw,
      uart_txd => txd, uart_rxd => '1',
      ps2_clk => '1', ps2_data => '1',
      vga_r => open, vga_g => open, vga_b => open, vga_hs => open, vga_vs => open,
      sd_reset => open, sd_sck => open, sd_cmd => open, sd_dat0 => '1', sd_dat3 => open,
      qspi_cs => qspi_cs, qspi_dq => qspi_dq,
      ddram_a => open, ddram_ba => open, ddram_ras_n => open, ddram_cas_n => open,
      ddram_we_n => open, ddram_cs_n => open, ddram_dm => open, ddram_dq => ddram_dq,
      ddram_dqs_p => ddram_dqs_p, ddram_dqs_n => ddram_dqs_n,
      ddram_clk_p => open, ddram_clk_n => open, ddram_cke => open, ddram_odt => open,
      clk100mhz => clk, cpu_resetn => resetn
   );

-- spi flash, read command 0x03 only
   process
      variable sh : std_logic_vector(31 downto 0);
      variable a : integer;
      variable byte : integer;
   begin
      qspi_dq(1) <= 'Z';
      wait until qspi_cs = '0';
      for i in 0 to 31 loop
         wait until rising_edge(sim_cclk) or qspi_cs = '1';
         exit when qspi_cs = '1';
         sh := sh(30 downto 0) & qspi_dq(0);
      end loop;
      if qspi_cs = '0' then
         assert sh(31 downto 24) = x"03" report "flash: unexpected command" severity error;
         a := to_integer(unsigned(sh(23 downto 0)));
         report "flash: read from " & integer'image(a);
         outer: loop
            if a >= offset and a - offset <= flash_image'high then
               byte := flash_image(a - offset);
            else
               byte := 255;
            end if;
            for b in 7 downto 0 loop
               wait until falling_edge(sim_cclk) or qspi_cs = '1';
               exit outer when qspi_cs = '1';
               if (byte / 2**b) mod 2 = 1 then qspi_dq(1) <= '1'; else qspi_dq(1) <= '0'; end if;
            end loop;
            a := a + 1;
         end loop;
         report "flash: deselected at " & integer'image(a);
      end if;
      wait until qspi_cs = '1';
   end process;

-- console
   process
      variable c : integer;
      variable line_s : string(1 to 200);
      variable n : integer := 0;
   begin
      wait until txd = '0';
      wait for bit_time * 1.5;
      c := 0;
      for i in 0 to 7 loop
         if txd = '1' then c := c + 2**i; end if;
         wait for bit_time;
      end loop;
      c := c mod 128;
      if c = 10 or c = 13 or n = 200 then
         if n > 0 then
            report "console: " & line_s(1 to n);
         end if;
         n := 0;
      elsif c >= 32 then
         n := n + 1;
         line_s(n) := character'val(c);
      end if;
   end process;

   process
   begin
      wait for 1 ms;
      report "led " & to_hstring(led);
      loop
         wait for 2 ms;
         report "led " & to_hstring(led);
      end loop;
   end process;
end sim;
