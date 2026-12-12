-- Testbench for the hx8k top: async sram model + uart receiver that prints the console output.
-- Optionally types the characters of tb_input into the console.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use std.textio.all;

entity tb is
   generic(
      bps : integer := 230400;
      tb_input : string := ""
   );
end tb;

architecture sim of tb is
signal clk : std_logic := '0';
signal sram_addr : std_logic_vector(17 downto 0);
signal sram_data : std_logic_vector(15 downto 0);
signal cs_n, oe_n, we_n : std_logic;
signal txd : std_logic;
signal rxd : std_logic := '1';
signal led1, led2 : std_logic;
type mem_t is array(0 to 2**18 - 1) of std_logic_vector(15 downto 0);
constant bit_time : time := 1 sec / bps;
signal prompts : integer := 0;
begin
   clk <= not clk after 5 ns;

   dut: entity work.hx8k
   generic map(cons_bps => bps, por_bits => 4)
   port map(
      led1 => led1, led2 => led2, but1 => '1', but2 => '1',
      uart_txd => txd, uart_rxd => rxd,
      ps2_clk => '1', ps2_data => '1',
      vga_r => open, vga_g => open, vga_b => open, vga_hs => open, vga_vs => open,
      sram_addr => sram_addr, sram_data => sram_data,
      sram_cs_n => cs_n, sram_oe_n => oe_n, sram_we_n => we_n,
      clk100mhz => clk
   );

   -- K6R4016V1D-10 style model: 10ns access, write on the rising edge of we_n
   sram: process
      variable mem : mem_t := (others => (others => '0'));
   begin
      wait on sram_addr, oe_n, we_n, cs_n, sram_data;
      if we_n'event and we_n = '1' and cs_n = '0' then
         mem(to_integer(unsigned(sram_addr))) := sram_data;
      end if;
      if cs_n = '0' and oe_n = '0' and we_n = '1' then
         sram_data <= (others => 'X'), mem(to_integer(unsigned(sram_addr))) after 10 ns;
      else
         sram_data <= (others => 'Z') after 4 ns;
      end if;
   end process;

   -- console receiver
   uartrx: process
      variable c : std_logic_vector(7 downto 0);
      variable l : line;
   begin
      wait until txd = '0';
      wait for bit_time / 2;
      for i in 0 to 7 loop
         wait for bit_time;
         c(i) := txd;
      end loop;
      wait for bit_time;
      c(7) := '0';
      if to_integer(unsigned(c)) = 10 then
         writeline(output, l);
      elsif to_integer(unsigned(c)) >= 32 then
         write(l, character'val(to_integer(unsigned(c))));
      elsif to_integer(unsigned(c)) /= 13 then
         write(l, string'("<") & integer'image(to_integer(unsigned(c))) & string'(">"));
      end if;
      if to_integer(unsigned(c)) = 64 then                           -- flush on the odt prompt '@'
         prompts <= prompts + 1;
         write(l, string'("    [") & time'image(now) & string'("]"));
         writeline(output, l);
      end if;
   end process;

   -- console transmitter: type tb_input ('|' = return, '/' = just wait for the next prompt)
   uarttx: process
      variable c : integer;
      variable seen : integer := 0;
   begin
      for i in tb_input'range loop
         if i = tb_input'left or tb_input(i - 1) = '|' or tb_input(i - 1) = '/' then
            wait until prompts > seen;
            seen := prompts;
            wait for bit_time * 20;
         end if;
         next when tb_input(i) = '/';                                -- '/' = wait for the next prompt, send nothing
         c := character'pos(tb_input(i));
         if tb_input(i) = '|' then c := 13; end if;
         rxd <= '0'; wait for bit_time;
         for b in 0 to 7 loop
            if (c / 2**b) mod 2 = 1 then rxd <= '1'; else rxd <= '0'; end if;
            wait for bit_time;
         end loop;
         rxd <= '1'; wait for bit_time * 3;
      end loop;
      wait;
   end process;
end sim;
