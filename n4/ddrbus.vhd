--
-- PDP2011 main memory in the Nexys A7 DDR2, through the LiteDRAM native port.
--
-- Like sdram.vhd on the Altera boards, this module makes the cpu clock: every cpu cycle
-- is cpuclk high for h_cycles, then low for at least l_cycles of the 75MHz LiteDRAM
-- system clock. When the cpu (or a dma master) addresses memory, the low half is
-- stretched until the DDR2 access is done, so the rest of PDP2011 never sees the latency.
-- Read data from memory is held stable for settle_cycles before the rising edge, like the
-- half cycle a block ram on the falling edge gives (the cpu's dati paths are long).
--
-- A direct-mapped write-through cache of 64-bit lines (2**cache_log2 lines, in block
-- ram) hides most of the read latency; cache_log2 = 0 disables it. Every bus master goes
-- through this one port, so dma needs no snooping.
--
-- DDR2 layout, in 64-bit native words: 0 .. 2**19-1 = the 4MB pdp11 22-bit physical
-- space; the rest of the 128MB is unused.
--

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ddrbus is
   generic(
      h_cycles : integer range 2 to 15 := 4;
      l_cycles : integer range 3 to 15 := 4;
      settle_cycles : integer range 1 to 15 := 3;                    -- read data is stable this long before cpuclk rises
      cache_log2 : integer range 0 to 13 := 12
   );
   port(
-- pdp2011 bus side
      addr : in std_logic_vector(21 downto 0);
      dati : out std_logic_vector(15 downto 0);
      dato : in std_logic_vector(15 downto 0);
      control_dati : in std_logic;
      control_dato : in std_logic;
      control_datob : in std_logic;
      mem_match : in std_logic;                                      -- '1' when addr is main memory

      cpuclk : out std_logic;
      cpureset : out std_logic;
      ext_reset : in std_logic;                                      -- '1' resets the pdp11 (button)

-- litedram native port
      cmd_valid : out std_logic;
      cmd_ready : in std_logic;
      cmd_we : out std_logic;
      cmd_addr : out std_logic_vector(23 downto 0);
      wdata_valid : out std_logic;
      wdata_ready : in std_logic;
      wdata_data : out std_logic_vector(63 downto 0);
      wdata_we : out std_logic_vector(7 downto 0);
      rdata_valid : in std_logic;
      rdata_ready : out std_logic;
      rdata_data : in std_logic_vector(63 downto 0);

      init_done : in std_logic;
      clk : in std_logic;                                            -- litedram user_clk
      rst : in std_logic                                             -- litedram user_rst
   );
end ddrbus;

architecture implementation of ddrbus is

constant idx_bits : integer := cache_log2;
constant tag_bits : integer := 19 - cache_log2;
constant cache_lines : integer := 2**cache_log2;

type state_type is (s_high, s_low, s_lookup, s_decide, s_rdwait, s_wrwait, s_fin);
signal state : state_type := s_high;

signal count : integer range 0 to 15 := 0;
signal lowcount : integer range 0 to 15 := 0;
signal cpuclk_r : std_logic := '0';
signal dati_r : std_logic_vector(15 downto 0) := (others => '0');

signal resetcount : integer range 0 to 255 := 255;
signal reset_r : std_logic := '1';

signal cmd_valid_r : std_logic := '0';
signal wdata_valid_r : std_logic := '0';
signal cmd_done : std_logic := '0';
signal wdata_done : std_logic := '0';

-- latched request
signal l_addr : std_logic_vector(21 downto 0);
signal l_dato : std_logic_vector(15 downto 0);
signal l_byte : std_logic;
signal l_write : std_logic;

-- cache
subtype line_type is std_logic_vector(63 downto 0);
subtype tagv_type is std_logic_vector(tag_bits downto 0);           -- valid & tag
-- the data rams are one byte wide each: a 64-bit wide memory would be mapped onto 4Kx9 block
-- rams with every 9th bit in a parity bit, and those bits don't work in the open toolchain
type byte_ram_type is array(0 to cache_lines - 1) of std_logic_vector(7 downto 0);
type tag_ram_type is array(0 to cache_lines - 1) of tagv_type;
signal tag_ram : tag_ram_type := (others => (others => '0'));
signal c_rdidx : integer range 0 to cache_lines - 1;
signal c_wridx : integer range 0 to cache_lines - 1;
signal c_q : line_type;
signal t_q : tagv_type;
signal c_we : std_logic := '0';
signal c_wdata : line_type;
signal c_wtag : tagv_type;

signal wmask : std_logic_vector(7 downto 0);
signal wline : line_type;

function word_of(l : line_type; w : std_logic_vector(1 downto 0)) return std_logic_vector is
begin
   case w is
      when "00" => return l(15 downto 0);
      when "01" => return l(31 downto 16);
      when "10" => return l(47 downto 32);
      when others => return l(63 downto 48);
   end case;
end function;

function merge(old : line_type; new_l : line_type; mask : std_logic_vector(7 downto 0)) return line_type is
   variable r : line_type;
begin
   for i in 0 to 7 loop
      if mask(i) = '1' then
         r(8*i+7 downto 8*i) := new_l(8*i+7 downto 8*i);
      else
         r(8*i+7 downto 8*i) := old(8*i+7 downto 8*i);
      end if;
   end loop;
   return r;
end function;

begin

   cpuclk <= cpuclk_r;
   cpureset <= reset_r;
   dati <= dati_r;
   cmd_valid <= cmd_valid_r;
   wdata_valid <= wdata_valid_r;
   rdata_ready <= '1';

-- write data and byte mask for the latched request
   wline <= l_dato & l_dato & l_dato & l_dato;
   process(l_addr, l_byte)
      variable m : std_logic_vector(7 downto 0);
   begin
      m := (others => '0');
      if l_byte = '1' then
         m(to_integer(unsigned(l_addr(2 downto 0)))) := '1';
      else
         m(2 * to_integer(unsigned(l_addr(2 downto 1)))) := '1';
         m(2 * to_integer(unsigned(l_addr(2 downto 1))) + 1) := '1';
      end if;
      wmask <= m;
   end process;

-- cache rams
   gen_cache: if cache_log2 > 0 generate
-- the cache is addressed from the latched address, never from the cpu's address bus: that
-- changes just after a rising edge of clk (cpuclk is made from clk), and an address that
-- changes inside the setup/hold window of an enabled block ram can corrupt its contents
      c_rdidx <= to_integer(unsigned(l_addr(idx_bits + 2 downto 3)));
      gen_bytes: for i in 0 to 7 generate
         signal data_ram : byte_ram_type;
      begin
         process(clk)
         begin
            if rising_edge(clk) then
               if c_we = '1' then
                  data_ram(c_wridx) <= c_wdata(8 * i + 7 downto 8 * i);
               end if;
               c_q(8 * i + 7 downto 8 * i) <= data_ram(c_rdidx);
            end if;
         end process;
      end generate;
      process(clk)
      begin
         if rising_edge(clk) then
            if c_we = '1' then
               tag_ram(c_wridx) <= c_wtag;
            end if;
            t_q <= tag_ram(c_rdidx);
         end if;
      end process;
   end generate;
   gen_nocache: if cache_log2 = 0 generate
      c_q <= (others => '0');
      t_q <= (others => '0');
   end generate;

   process(clk)
      variable hit : boolean;
   begin
      if rising_edge(clk) then
         c_we <= '0';

         if cmd_valid_r = '1' and cmd_ready = '1' then
            cmd_valid_r <= '0';
            cmd_done <= '1';
         end if;
         if wdata_valid_r = '1' and wdata_ready = '1' then
            wdata_valid_r <= '0';
            wdata_done <= '1';
         end if;

         if rst = '1' then
            state <= s_high;
            cpuclk_r <= '0';
            reset_r <= '1';
            resetcount <= 255;
            cmd_valid_r <= '0';
            wdata_valid_r <= '0';
            count <= 0;
         else
            case state is

               when s_high =>
                  if count = h_cycles - 1 then
                     cpuclk_r <= '0';
                     count <= 0;
                     lowcount <= 1;
                     state <= s_low;
                  else
                     count <= count + 1;
                  end if;

-- cpuclk just fell; the cpu drove the bus at the rising edge, h_cycles ago, so the
-- address and control lines are stable. Latch them; the cache is read at the next edge.
               when s_low =>
                  l_addr <= addr;
                  l_dato <= dato;
                  l_byte <= control_datob;
                  l_write <= control_dato;
                  lowcount <= lowcount + 1;
                  if mem_match = '1' and (control_dati = '1' or control_dato = '1') and init_done = '1' then
                     state <= s_lookup;
                  else
                     state <= s_fin;
                  end if;

-- the block rams read the latched address at this edge
               when s_lookup =>
                  lowcount <= lowcount + 1;
                  state <= s_decide;

               when s_decide =>
                  lowcount <= lowcount + 1;
                  hit := cache_log2 > 0 and t_q(tag_bits) = '1' and t_q(tag_bits - 1 downto 0) = l_addr(21 downto 22 - tag_bits);
                  cmd_addr <= "00000" & l_addr(21 downto 3);
                  if l_write = '1' then
                     cmd_we <= '1';
                     cmd_valid_r <= '1';
                     cmd_done <= '0';
                     wdata_data <= wline;
                     wdata_we <= wmask;
                     wdata_valid_r <= '1';
                     wdata_done <= '0';
                     if hit then                                     -- write through, update a hit line
                        c_wridx <= to_integer(unsigned(l_addr(idx_bits + 2 downto 3)));
                        c_wdata <= merge(c_q, wline, wmask);
                        c_wtag <= t_q;
                        c_we <= '1';
                     end if;
                     state <= s_wrwait;
                  elsif hit then
                     dati_r <= word_of(c_q, l_addr(2 downto 1));
                     state <= s_fin;
                  else
                     cmd_we <= '0';
                     cmd_valid_r <= '1';
                     cmd_done <= '0';
                     state <= s_rdwait;
                  end if;

               when s_rdwait =>
                  if lowcount /= 15 then
                     lowcount <= lowcount + 1;
                  end if;
                  if rdata_valid = '1' then
                     dati_r <= word_of(rdata_data, l_addr(2 downto 1));
                     if cache_log2 > 0 then
                        c_wridx <= to_integer(unsigned(l_addr(idx_bits + 2 downto 3)));
                        c_wdata <= rdata_data;
                        c_wtag <= '1' & l_addr(21 downto 22 - tag_bits);
                        c_we <= '1';
                     end if;
                     state <= s_fin;
                  end if;

               when s_wrwait =>
                  if lowcount /= 15 then
                     lowcount <= lowcount + 1;
                  end if;
                  if (cmd_done = '1' or (cmd_valid_r = '1' and cmd_ready = '1'))
                  and (wdata_done = '1' or (wdata_valid_r = '1' and wdata_ready = '1')) then
                     state <= s_fin;
                  end if;

-- end of the low half: the next rising edge
               when s_fin =>
                  if count < settle_cycles - 1 then
                     count <= count + 1;                             -- count is 0 here: it was cleared when cpuclk fell
                     if lowcount /= 15 then
                        lowcount <= lowcount + 1;
                     end if;
                  elsif lowcount >= l_cycles - 1 then
                     cpuclk_r <= '1';
                     count <= 0;
                     state <= s_high;
                     if reset_r = '1' then
                        if init_done = '1' then
                           if resetcount = 0 then
                              reset_r <= '0';
                           else
                              resetcount <= resetcount - 1;
                           end if;
                        end if;
                     end if;
                     if ext_reset = '1' then
                        reset_r <= '1';
                        resetcount <= 255;
                     end if;
                  else
                     lowcount <= lowcount + 1;
                  end if;

            end case;
         end if;
      end if;
   end process;

end implementation;
