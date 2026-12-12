--
-- Main memory for the minimal PDP2011 system, built from on-chip block ram.
--
-- Clocked on the falling edge of the cpu clock (pass not cpuclk), like the other
-- bus slaves inside unibus.vhd, so read data is valid before the next rising edge.
--
-- ram_words_log2 sets the size: 15 = 64KB, 16 = 128KB, 17 = 256KB.
--
-- The memory is split into banks of 4K x 8 (one RAMB36 each, per byte lane), so
-- yosys never builds cascaded block rams: nextpnr-xilinx cannot route the
-- dedicated cascade wires between RAMB36 sites.
--

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ram is
   generic(
      ram_words_log2 : integer range 12 to 20 := 17
   );
   port(
      addr : in std_logic_vector(21 downto 0);
      dati : out std_logic_vector(15 downto 0);
      dato : in std_logic_vector(15 downto 0);
      control_dati : in std_logic;
      control_dato : in std_logic;
      control_datob : in std_logic;
      addr_match : out std_logic;
      clk : in std_logic
   );
end ram;

architecture implementation of ram is

constant bank_log2 : integer := 12;                                  -- 4K entries per bank
constant nbanks : integer := 2**(ram_words_log2 - bank_log2);

subtype byte is std_logic_vector(7 downto 0);
type bank_type is array(0 to 2**bank_log2 - 1) of byte;
type bankout_type is array(0 to nbanks - 1) of std_logic_vector(15 downto 0);

signal match : std_logic;
signal widx : unsigned(bank_log2 - 1 downto 0);
signal bank : integer range 0 to nbanks - 1;
signal bank_q : integer range 0 to nbanks - 1 := 0;
signal bankout : bankout_type;
signal we_lo : std_logic;
signal we_hi : std_logic;

begin

   -- match everything below the top of ram, and never the i/o page (17760000 and up)
   match <= '1' when unsigned(addr(21 downto ram_words_log2 + 1)) = 0 and addr(21 downto 13) /= "111111111" else '0';
   addr_match <= match;

   widx <= unsigned(addr(bank_log2 downto 1));
   bank <= to_integer(unsigned(addr(ram_words_log2 downto bank_log2 + 1)));

   we_lo <= '1' when match = '1' and control_dato = '1' and (control_datob = '0' or addr(0) = '0') else '0';
   we_hi <= '1' when match = '1' and control_dato = '1' and (control_datob = '0' or addr(0) = '1') else '0';

   banks: for i in 0 to nbanks - 1 generate
      signal meme : bank_type;
      signal memo : bank_type;
   begin
      process(clk)
      begin
         if rising_edge(clk) then
            if we_lo = '1' and bank = i then
               meme(to_integer(widx)) <= dato(7 downto 0);
            end if;
            bankout(i)(7 downto 0) <= meme(to_integer(widx));
         end if;
      end process;

      process(clk)
      begin
         if rising_edge(clk) then
            if we_hi = '1' and bank = i then
               memo(to_integer(widx)) <= dato(15 downto 8);
            end if;
            bankout(i)(15 downto 8) <= memo(to_integer(widx));
         end if;
      end process;
   end generate;

   process(clk)
   begin
      if rising_edge(clk) then
         bank_q <= bank;
      end if;
   end process;

   dati <= bankout(bank_q);

end implementation;
