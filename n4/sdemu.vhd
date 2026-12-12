--
-- Ram disk for PDP2011: an SD card emulated in SPI mode, with its sectors in the DDR2.
--
-- The PDP2011 disk controllers (rh11, rl11, rk11) talk to an SD card through sdspi.vhd.
-- Wiring their SPI lines to this module instead of the microSD slot turns the DDR2
-- into the disk, without changing the controllers. The card is an SDHC card (block
-- addressed) of disk_sectors sectors; sector n is at ddr word disk_base + 64*n.
--
-- The SPI lines are oversampled on clk (the litedram 75MHz clock; sdspi runs SCK at
-- 12.5MHz). MOSI is taken at the falling edge of SCK, and MISO changes just after the
-- rising edge at which sdspi samples it, so a response bit set up at a falling edge
-- appears one SCK later. The commands sdspi uses are implemented: CMD0, 8, 55, ACMD41,
-- CMD58, 16, 1, 17 (read) and 24 (write).
--

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity sdemu is
   generic(
      disk_base : integer := 16#80000#;                              -- 64-bit ddr word address of sector 0
      disk_sectors : integer := 253952                               -- 124MB: what is left of 128MB above the 4MB of main memory
   );
   port(
      sd_cs : in std_logic;
      sd_sclk : in std_logic;
      sd_mosi : in std_logic;
      sd_miso : out std_logic;

      d_req : out std_logic;
      d_we : out std_logic;
      d_addr : out std_logic_vector(23 downto 0);
      d_wdata : out std_logic_vector(63 downto 0);
      d_rdata : in std_logic_vector(63 downto 0);
      d_ack : in std_logic;

      activity : out std_logic;
      clk : in std_logic;
      rst : in std_logic
   );
end sdemu;

architecture implementation of sdemu is

signal sclk_s : std_logic_vector(2 downto 0) := "000";
signal mosi_s : std_logic_vector(1 downto 0) := "11";
signal cs_s : std_logic_vector(1 downto 0) := "11";
signal rise, fall : std_logic;
signal mosi_bit : std_logic;

-- receive side
type r_state_type is (r_cmd_wait, r_cmd, r_busy, r_wtoken, r_wdata);
signal r_state : r_state_type := r_cmd_wait;
signal r_shift : std_logic_vector(47 downto 0);
signal r_count : integer range 0 to 4111 := 0;
signal app_cmd : std_logic := '0';
signal idle_flag : std_logic := '1';

-- transmit side: a shift register for responses, then optionally a data block or busy
signal t_shift : std_logic_vector(47 downto 0) := (others => '1');
signal t_count : integer range 0 to 48 := 0;
type t_after_type is (t_none, t_data, t_busy);
signal t_after : t_after_type := t_none;
signal t_data_count : integer range 0 to 4127 := 0;                 -- token (8) + 4096 data + 16 crc bits
signal t_sending : std_logic := '0';
signal miso_r : std_logic := '1';

-- sector buffer, 64 x 64 bits
type buf_type is array(0 to 63) of std_logic_vector(63 downto 0);
signal sbuf : buf_type;
signal buf_wa : integer range 0 to 63;
signal buf_wd : std_logic_vector(63 downto 0);
signal buf_we : std_logic := '0';
signal buf_ra : integer range 0 to 63;
signal tx_ra : integer range 0 to 63 := 0;
signal buf_q : std_logic_vector(63 downto 0);
signal cur_word : std_logic_vector(63 downto 0);

-- incoming data assembly
signal in_word : std_logic_vector(63 downto 0);

-- ddr transfer
type x_state_type is (x_idle, x_read, x_read_ack, x_write_load, x_write_req, x_write_ack);
signal x_state : x_state_type := x_idle;
signal x_word : integer range 0 to 63 := 0;
signal x_sector : unsigned(31 downto 0);
signal x_start_read : std_logic := '0';
signal x_start_write : std_logic := '0';
signal x_done : std_logic := '0';                                    -- buffer filled / written back
signal d_req_r : std_logic := '0';

begin

   sd_miso <= miso_r;
   d_req <= d_req_r;
   activity <= '0' when x_state = x_idle else '1';

   buf_ra <= x_word when x_state = x_write_load or x_state = x_write_req else tx_ra;

   rise <= sclk_s(1) and not sclk_s(2);
   fall <= sclk_s(2) and not sclk_s(1);
   mosi_bit <= mosi_s(1);

   process(clk)
   begin
      if rising_edge(clk) then
         sclk_s <= sclk_s(1 downto 0) & sd_sclk;
         mosi_s <= mosi_s(0) & sd_mosi;
         cs_s <= cs_s(0) & sd_cs;
      end if;
   end process;

-- sector buffer
   process(clk)
   begin
      if rising_edge(clk) then
         if buf_we = '1' then
            sbuf(buf_wa) <= buf_wd;
         end if;
         buf_q <= sbuf(buf_ra);
      end if;
   end process;

-- spi protocol
   process(clk)
      variable cmd : integer range 0 to 63;
      variable arg : std_logic_vector(31 downto 0);
      variable r1 : std_logic_vector(7 downto 0);
      variable bitn : integer range 0 to 4095;
   begin
      if rising_edge(clk) then
         x_start_read <= '0';
         x_start_write <= '0';
         buf_we <= '0';

         if rst = '1' then
            r_state <= r_cmd_wait;
            t_count <= 0;
            t_after <= t_none;
            t_sending <= '0';
            miso_r <= '1';
            idle_flag <= '1';
            app_cmd <= '0';
         elsif cs_s(1) = '1' then
            -- deselected: drop any half-received command
            if r_state = r_cmd then
               r_state <= r_cmd_wait;
            end if;
            miso_r <= '1';
         else

-- transmit: change miso right after the host sampled it
            if rise = '1' then
               if t_count /= 0 then
                  miso_r <= t_shift(47);
                  t_shift <= t_shift(46 downto 0) & '1';
                  t_count <= t_count - 1;
               elsif t_after = t_data then
                  if x_done = '0' then
                     miso_r <= '1';                                  -- still fetching the sector
                  elsif t_sending = '0' then
                     t_sending <= '1';
                     t_data_count <= 0;
                     miso_r <= '1';                                  -- first bit of the 0xfe token
                     tx_ra <= 0;
                  else
                     if t_data_count < 7 then
                        miso_r <= '1';
                        if t_data_count = 6 then
                           cur_word <= buf_q;                        -- word 0
                           tx_ra <= 1;
                        end if;
                     elsif t_data_count = 7 then
                        miso_r <= '0';                               -- last bit of the token
                     elsif t_data_count < 8 + 4096 then
                        bitn := t_data_count - 8;
                        -- byte k of the sector is bits 8*(k mod 8) .. +7 of word k/8, msb first
                        miso_r <= cur_word(8 * ((bitn / 8) mod 8) + 7 - (bitn mod 8));
                        if bitn mod 64 = 63 then
                           cur_word <= buf_q;
                           if tx_ra /= 63 then
                              tx_ra <= tx_ra + 1;
                           end if;
                        end if;
                     else
                        miso_r <= '1';                               -- crc, not checked by sdspi
                     end if;
                     if t_data_count = 8 + 4096 + 15 then
                        t_after <= t_none;
                        t_sending <= '0';
                     else
                        t_data_count <= t_data_count + 1;
                     end if;
                  end if;
               elsif t_after = t_busy then
                  if x_state = x_idle and x_start_write = '0' then
                     miso_r <= '1';
                     t_after <= t_none;
                  else
                     miso_r <= '0';
                  end if;
               else
                  miso_r <= '1';
               end if;
            end if;

-- receive: sample mosi in the middle of the bit
            if fall = '1' then
               case r_state is

                  when r_cmd_wait =>
                     if mosi_bit = '0' then
                        r_shift <= (0 => '0', others => '1');
                        r_count <= 1;
                        r_state <= r_cmd;
                     end if;

                  when r_cmd =>
                     r_shift <= r_shift(46 downto 0) & mosi_bit;
                     if r_count = 47 then
                        r_state <= r_cmd_wait;
                        cmd := to_integer(unsigned(r_shift(44 downto 39)));     -- r_shift(46 downto 0) & bit = full command
                        arg := r_shift(38 downto 7);
                        r1 := "0000000" & idle_flag;
                        t_shift <= x"ff" & r1 & x"ffffffff";
                        t_count <= 16;
                        app_cmd <= '0';
                        case cmd is
                           when 0 =>
                              idle_flag <= '1';
                              t_shift <= x"ff" & x"01" & x"ffffffff";
                           when 8 =>
                              t_shift <= x"ff" & r1 & x"00000" & arg(11 downto 0);
                              t_count <= 48;
                           when 55 =>
                              app_cmd <= '1';
                           when 41 | 1 =>
                              idle_flag <= '0';
                              t_shift <= x"ff" & x"00" & x"ffffffff";
                           when 58 =>
                              t_shift <= x"ff" & r1 & x"c0ff8000";       -- powered up, ccs (sdhc), 2.7-3.6V
                              t_count <= 48;
                           when 16 =>
                              null;
                           when 17 =>
                              if unsigned(arg) >= disk_sectors then
                                 t_shift <= x"ff" & (r1 or x"40") & x"ffffffff";
                              else
                                 x_sector <= unsigned(arg);
                                 x_start_read <= '1';
                                 t_after <= t_data;
                                 t_sending <= '0';
                              end if;
                           when 24 =>
                              if unsigned(arg) >= disk_sectors then
                                 t_shift <= x"ff" & (r1 or x"40") & x"ffffffff";
                              else
                                 x_sector <= unsigned(arg);
                                 r_state <= r_wtoken;
                              end if;
                           when others =>
                              t_shift <= x"ff" & (r1 or x"04") & x"ffffffff";
                        end case;
                     else
                        r_count <= r_count + 1;
                     end if;

                  when r_wtoken =>
                     if mosi_bit = '0' then                          -- start token 0xfe
                        r_count <= 0;
                        r_state <= r_wdata;
                     end if;

                  when r_wdata =>
                     bitn := r_count mod 4096;
                     if r_count < 4096 then
                        in_word(8 * ((bitn / 8) mod 8) + 7 - (bitn mod 8)) <= mosi_bit;
                        if bitn mod 64 = 63 then
                           buf_wa <= bitn / 64;
                           buf_wd <= in_word;
                           buf_wd(8 * ((bitn / 8) mod 8) + 7 - (bitn mod 8)) <= mosi_bit;
                           buf_we <= '1';
                        end if;
                     end if;
                     if r_count = 4096 + 15 then
                        -- data response xxx0 010 1 = accepted, then busy (zeros) until written
                        t_shift <= "11100101" & x"ffffffffff";
                        t_count <= 8;
                        t_after <= t_busy;
                        x_start_write <= '1';
                        r_state <= r_cmd_wait;
                     else
                        r_count <= r_count + 1;
                     end if;

                  when others =>
                     r_state <= r_cmd_wait;

               end case;
            end if;
         end if;

-- the ddr transfer may write the buffer too
         if x_state = x_read_ack and d_ack = '1' then
            buf_wa <= x_word;
            buf_wd <= d_rdata;
            buf_we <= '1';
         end if;
      end if;
   end process;

-- ddr side: fill the buffer from a sector, or write it back
   process(clk)
   begin
      if rising_edge(clk) then
         if rst = '1' then
            x_state <= x_idle;
            d_req_r <= '0';
            x_done <= '0';
         else
            case x_state is
               when x_idle =>
                  x_word <= 0;
                  if x_start_read = '1' then
                     x_done <= '0';
                     x_state <= x_read;
                  elsif x_start_write = '1' then
                     x_state <= x_write_load;
                  end if;

               when x_read =>
                  d_addr <= std_logic_vector(to_unsigned(disk_base, 24) + resize(x_sector(17 downto 0) & to_unsigned(x_word, 6), 24));
                  d_we <= '0';
                  d_req_r <= '1';
                  x_state <= x_read_ack;

               when x_read_ack =>
                  if d_ack = '1' then
                     d_req_r <= '0';
                     if x_word = 63 then
                        x_done <= '1';
                        x_state <= x_idle;
                     else
                        x_word <= x_word + 1;
                        x_state <= x_read;
                     end if;
                  end if;

-- the buffer read port belongs to the transmitter, which is idle while a write is busy
               when x_write_load =>
                  x_state <= x_write_req;

               when x_write_req =>
                  d_addr <= std_logic_vector(to_unsigned(disk_base, 24) + resize(x_sector(17 downto 0) & to_unsigned(x_word, 6), 24));
                  d_wdata <= buf_q;
                  d_we <= '1';
                  d_req_r <= '1';
                  x_state <= x_write_ack;

               when x_write_ack =>
                  if d_ack = '1' then
                     d_req_r <= '0';
                     if x_word = 63 then
                        x_state <= x_idle;
                     else
                        x_word <= x_word + 1;
                        x_state <= x_write_load;
                     end if;
                  end if;
            end case;
         end if;
      end if;
   end process;

end implementation;
