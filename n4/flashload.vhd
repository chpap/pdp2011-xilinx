--
-- Ram disk loader for the Nexys A7: reads an LZ4-compressed disk image from the
-- QSPI configuration flash and unpacks it into the DDR2 ram disk area, through the
-- second client port of ddrbus.vhd. The pdp11 is held in reset until it is done.
--
-- Image format, written by mkramdisk.py at flash byte offset flash_offset:
--    "PDPZ"                     magic
--    u32 little endian          uncompressed size in bytes
--    u32                        reserved (0)
--    then blocks:  u32 little endian compressed size n (0 = end), n bytes of one
--                  raw LZ4 block (independent, <= 4MB uncompressed)
-- If the magic is missing, nothing is loaded and the disk is left as it is.
--
-- The flash is read with the plain 0x03 read command at clk/4, through STARTUPE2
-- (the flash clock is the configuration clock pin). LZ4 matches are copied out of a
-- 64KB history window in block ram, built from 4K x 8 banks so that nextpnr-xilinx
-- never needs cascaded RAMB36s.
--

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity flashload is
   generic(
      flash_offset : integer := 16#400000#;                          -- byte offset of the image in the flash
      disk_base : integer := 16#80000#;                              -- ram disk start, in 64-bit ddr words
      disk_words : integer := 253952 * 64                            -- ram disk size, in 64-bit ddr words
   );
   port(
      busy : out std_logic;                                          -- '1' while loading
      status : out std_logic_vector(3 downto 0);                     -- 0001 loading, 0010 done, 0100 no image, 1000 bad image
      progress : out std_logic_vector(7 downto 0);                   -- uncompressed MB loaded

      flash_cs_n : out std_logic;
      flash_mosi : out std_logic;
      flash_miso : in std_logic;
      flash_sck : out std_logic;                                     -- to STARTUPE2 USRCCLKO

      d_req : out std_logic;
      d_we : out std_logic;
      d_addr : out std_logic_vector(23 downto 0);
      d_wdata : out std_logic_vector(63 downto 0);
      d_ack : in std_logic;

      start : in std_logic;                                          -- '1' when the ddr2 is ready
      clk : in std_logic;
      rst : in std_logic
   );
end flashload;

architecture implementation of flashload is

-- flash byte reader
type f_state_type is (f_wait, f_dummy, f_cmd, f_data, f_have, f_stop);
signal f_state : f_state_type := f_wait;
signal f_phase : unsigned(1 downto 0) := "00";
signal f_shift : std_logic_vector(31 downto 0);
signal f_bits : integer range 0 to 31 := 0;
signal f_wait_count : unsigned(15 downto 0) := (others => '0');
signal f_byte : std_logic_vector(7 downto 0);
signal f_valid : std_logic := '0';
signal f_take : std_logic;
signal f_sck : std_logic := '0';
signal f_cs_n : std_logic := '1';
signal f_stop_req : std_logic := '0';

-- decoder
type z_state_type is (
   s_idle, s_magic, s_size, s_resv, s_blen, s_token, s_litext, s_lit, s_offlo, s_offhi, s_mlext,
   s_match_rd, s_match_wait, s_match_wr, s_done, s_nomagic, s_bad, s_flush
);
signal z_state : z_state_type := s_idle;
signal z_count : integer range 0 to 3 := 0;
signal z_word : std_logic_vector(31 downto 0);
signal z_blen : unsigned(31 downto 0);                               -- compressed bytes left in this block
signal z_lit : unsigned(31 downto 0);
signal z_ml : unsigned(31 downto 0);
signal z_off : unsigned(15 downto 0);
signal z_total : unsigned(31 downto 0);                              -- bytes still to write

-- output: history window + 64-bit word assembly
signal outpos : unsigned(31 downto 0) := (others => '0');            -- bytes written
signal o_byte : std_logic_vector(7 downto 0);
signal o_we : std_logic;
signal w_rdaddr : unsigned(15 downto 0);
signal w_q : std_logic_vector(7 downto 0);

type bank_type is array(0 to 4095) of std_logic_vector(7 downto 0);
type bankq_type is array(0 to 15) of std_logic_vector(7 downto 0);
signal bankq : bankq_type;
signal rd_bank_q : integer range 0 to 15 := 0;

signal acc : std_logic_vector(63 downto 0);
signal acc_full : std_logic := '0';                                  -- a 64-bit word is waiting for the ddr
signal d_req_r : std_logic := '0';
signal d_word : unsigned(23 downto 0);

signal busy_r : std_logic := '1';
signal status_r : std_logic_vector(3 downto 0) := "0001";

begin

   busy <= busy_r;
   status <= status_r;
   progress <= std_logic_vector(outpos(27 downto 20));
   flash_cs_n <= f_cs_n;
   flash_sck <= f_sck;
   flash_mosi <= f_shift(31);
   d_req <= d_req_r;
   d_we <= '1';
   d_addr <= std_logic_vector(d_word);

-- history window: 16 banks of 4K x 8
   banks: for i in 0 to 15 generate
      signal mem : bank_type;
   begin
      process(clk)
      begin
         if rising_edge(clk) then
            if o_we = '1' and to_integer(outpos(15 downto 12)) = i then
               mem(to_integer(outpos(11 downto 0))) <= o_byte;
            end if;
            bankq(i) <= mem(to_integer(w_rdaddr(11 downto 0)));
         end if;
      end process;
   end generate;
   process(clk)
   begin
      if rising_edge(clk) then
         rd_bank_q <= to_integer(w_rdaddr(15 downto 12));
      end if;
   end process;
   w_q <= bankq(rd_bank_q);

-- flash reader: one byte at a time, f_valid until f_take
   process(clk)
   begin
      if rising_edge(clk) then
         if rst = '1' then
            f_state <= f_wait;
            f_cs_n <= '1';
            f_sck <= '0';
            f_valid <= '0';
            f_wait_count <= (others => '0');
         else
            if f_take = '1' then
               f_valid <= '0';
            end if;
            case f_state is
               when f_wait =>
                  f_cs_n <= '1';
                  f_sck <= '0';
                  if start = '1' then
                     f_wait_count <= f_wait_count + 1;
                     if f_wait_count = x"ffff" then
                        f_bits <= 7;
                        f_phase <= "00";
                        f_state <= f_dummy;
                     end if;
                  end if;

-- a few clocks with cs high: STARTUPE2 swallows the first ones after configuration
               when f_dummy =>
                  f_phase <= f_phase + 1;
                  if f_phase = 1 then f_sck <= '1'; end if;
                  if f_phase = 3 then
                     f_sck <= '0';
                     if f_bits = 0 then
                        f_shift <= x"03" & std_logic_vector(to_unsigned(flash_offset, 24));
                        f_bits <= 31;
                        f_cs_n <= '0';
                        f_state <= f_cmd;
                     else
                        f_bits <= f_bits - 1;
                     end if;
                  end if;

               when f_cmd =>
                  f_phase <= f_phase + 1;
                  if f_phase = 1 then f_sck <= '1'; end if;
                  if f_phase = 3 then
                     f_sck <= '0';
                     f_shift <= f_shift(30 downto 0) & '0';
                     if f_bits = 0 then
                        f_bits <= 7;
                        f_state <= f_data;
                     else
                        f_bits <= f_bits - 1;
                     end if;
                  end if;

               when f_data =>
                  f_phase <= f_phase + 1;
                  if f_phase = 1 then f_sck <= '1'; end if;
                  if f_phase = 2 then
                     f_byte <= f_byte(6 downto 0) & flash_miso;
                  end if;
                  if f_phase = 3 then
                     f_sck <= '0';
                     if f_bits = 0 then
                        f_state <= f_have;
                     else
                        f_bits <= f_bits - 1;
                     end if;
                  end if;

-- byte ready; the clock is stopped (sck low) until the decoder took it
               when f_have =>
                  if f_valid = '0' and f_take = '0' then
                     if f_stop_req = '1' then
                        f_state <= f_stop;
                     else
                        f_valid <= '1';
                     end if;
                  elsif f_take = '1' then
                     f_bits <= 7;
                     f_phase <= "00";
                     f_state <= f_data;
                  end if;

               when f_stop =>
                  f_cs_n <= '1';
                  f_sck <= '0';
                  f_valid <= '0';

            end case;
         end if;
      end if;
   end process;

-- lz4 decoder + ddr writer
   process(clk)
      variable b : std_logic_vector(7 downto 0);
      variable w32 : std_logic_vector(31 downto 0);
      variable can_out : boolean;
   begin
      if rising_edge(clk) then
         f_take <= '0';
         o_we <= '0';

-- ddr side: write the assembled word, then free the accumulator
         if d_req_r = '1' and d_ack = '1' then
            d_req_r <= '0';
            acc_full <= '0';
         end if;

-- one byte goes out when o_we is set: into the window, and into the accumulator
         if o_we = '1' then
            acc(8 * to_integer(outpos(2 downto 0)) + 7 downto 8 * to_integer(outpos(2 downto 0))) <= o_byte;
            if outpos(2 downto 0) = "111" then
               acc_full <= '1';
               d_req_r <= '1';
               d_word <= to_unsigned(disk_base, 24) + outpos(26 downto 3);
            end if;
            outpos <= outpos + 1;
         end if;

         -- a byte can be produced this cycle if the previous one has not filled the accumulator
         -- and the accumulator is not waiting for the ddr
         can_out := acc_full = '0' and not (o_we = '1' and outpos(2 downto 0) = "111");

         if rst = '1' then
            z_state <= s_idle;
            busy_r <= '1';
            status_r <= "0001";
            outpos <= (others => '0');
            acc_full <= '0';
            d_req_r <= '0';
            f_stop_req <= '0';
         else
            case z_state is

               when s_idle =>
                  if start = '1' then
                     z_count <= 0;
                     z_state <= s_magic;
                  end if;

               when s_magic | s_size | s_resv | s_blen | s_offlo | s_offhi =>
                  if f_valid = '1' and f_take = '0' then
                     f_take <= '1';
                     b := f_byte;
                     w32 := b & z_word(31 downto 8);
                     z_word <= w32;
                     case z_state is
                        when s_offlo =>
                           z_off(7 downto 0) <= unsigned(b);
                           z_blen <= z_blen - 1;
                           z_state <= s_offhi;
                        when s_offhi =>
                           z_off(15 downto 8) <= unsigned(b);
                           z_blen <= z_blen - 1;
                           if z_ml = 15 then
                              z_state <= s_mlext;
                           else
                              z_ml <= z_ml + 4;
                              z_state <= s_match_rd;
                           end if;
                        when others =>
                           if z_count = 3 then
                              z_count <= 0;
                              case z_state is
                                 when s_magic =>
                                    if w32 = x"5a504450" then          -- "PDPZ"
                                       z_state <= s_size;
                                    else
                                       z_state <= s_nomagic;
                                    end if;
                                 when s_size =>
                                    z_total <= unsigned(w32);
                                    if unsigned(w32) > to_unsigned(disk_words, 29) & "000" then
                                       z_state <= s_bad;
                                    else
                                       z_state <= s_resv;
                                    end if;
                                 when s_resv =>
                                    z_state <= s_blen;
                                 when others =>                                          -- z_blen
                                    z_blen <= unsigned(w32);
                                    if w32 = x"00000000" then
                                       z_state <= s_flush;
                                    else
                                       z_state <= s_token;
                                    end if;
                              end case;
                           else
                              z_count <= z_count + 1;
                           end if;
                     end case;
                  end if;

               when s_token =>
                  if z_blen = 0 then
                     z_count <= 0;
                     z_state <= s_blen;                              -- end of block
                  elsif f_valid = '1' and f_take = '0' then
                     f_take <= '1';
                     z_blen <= z_blen - 1;
                     z_lit <= resize(unsigned(f_byte(7 downto 4)), 32);
                     z_ml <= resize(unsigned(f_byte(3 downto 0)), 32);
                     if f_byte(7 downto 4) = "1111" then
                        z_state <= s_litext;
                     else
                        z_state <= s_lit;
                     end if;
                  end if;

               when s_litext | s_mlext =>
                  if f_valid = '1' and f_take = '0' then
                     f_take <= '1';
                     z_blen <= z_blen - 1;
                     if z_state = s_litext then
                        z_lit <= z_lit + unsigned(f_byte);
                        if f_byte /= x"ff" then
                           z_state <= s_lit;
                        end if;
                     else
                        z_ml <= z_ml + unsigned(f_byte);
                        if f_byte /= x"ff" then
                           z_ml <= z_ml + unsigned(f_byte) + 4;
                           z_state <= s_match_rd;
                        end if;
                     end if;
                  end if;

               when s_lit =>
                  if z_lit = 0 then
                     if z_blen = 0 then
                        z_count <= 0;
                        z_state <= s_blen;                           -- last sequence of the block
                     else
                        z_state <= s_offlo;
                     end if;
                  elsif f_valid = '1' and f_take = '0' and can_out then
                     f_take <= '1';
                     z_blen <= z_blen - 1;
                     z_lit <= z_lit - 1;
                     if z_total /= 0 then
                        o_byte <= f_byte;
                        o_we <= '1';
                        z_total <= z_total - 1;
                     end if;
                  end if;

-- match copy, two cycles per byte: read the window, then write the byte back out
               when s_match_rd =>
                  if z_ml = 0 then
                     z_state <= s_token;
                  elsif z_off = 0 then
                     z_state <= s_bad;
                  elsif can_out and o_we = '0' then
                     w_rdaddr <= outpos(15 downto 0) - z_off;
                     z_state <= s_match_wait;
                  end if;

               when s_match_wait =>
                  z_state <= s_match_wr;                             -- window read in flight

               when s_match_wr =>
                  z_ml <= z_ml - 1;
                  if z_total /= 0 then
                     o_byte <= w_q;
                     o_we <= '1';
                     z_total <= z_total - 1;
                  end if;
                  z_state <= s_match_rd;

               when s_flush =>
                  -- write out a partial last word, then stop
                  if acc_full = '0' and o_we = '0' then
                     if outpos(2 downto 0) /= "000" then
                        acc_full <= '1';
                        d_req_r <= '1';
                        d_word <= to_unsigned(disk_base, 24) + outpos(26 downto 3);
                        outpos <= outpos + (8 - outpos(2 downto 0));
                     else
                        f_stop_req <= '1';
                        status_r <= "0010";
                        z_state <= s_done;
                     end if;
                  end if;

               when s_done =>
                  if acc_full = '0' then
                     busy_r <= '0';
                  end if;

               when s_nomagic =>
                  f_stop_req <= '1';
                  status_r <= "0100";
                  busy_r <= '0';

               when s_bad =>
                  f_stop_req <= '1';
                  status_r <= "1000";
                  busy_r <= '0';

            end case;
         end if;
      end if;
   end process;

end implementation;
