--
-- Testbench for the n4bsd build: simulated litedram (sim/litedram_sim.vhd) as main
-- memory, a behavioural SD card on the microSD pins, and the console (sw0 on: KL11 on the
-- uart pins) decoded and printed. The card's sector 0 holds a small boot block that
-- prints "BOOT OK" from DDR2 main memory, so a full run shows the pdp2011 boot rom, the
-- rh70 reading the card, and the cpu executing out of the DDR2.
--
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_bsd is
   generic(
      have_vt : integer range 0 to 1 := 0;
      sw_init : integer range 0 to 7 := 1;
      vga_out : string := ""
   );
end tb_bsd;

architecture sim of tb_bsd is
   signal clk : std_logic := '0';
   signal resetn : std_logic := '1';
   signal led : std_logic_vector(15 downto 0);
   signal sw : std_logic_vector(2 downto 0) := std_logic_vector(to_unsigned(sw_init, 3));
   signal vga_r, vga_g, vga_b : std_logic_vector(3 downto 0);
   signal vga_hs, vga_vs : std_logic;
   signal txd : std_logic;
   signal sd_sck, sd_cmd, sd_dat3 : std_logic;
   signal sd_dat0 : std_logic := '1';
   signal ddram_dq : std_logic_vector(15 downto 0);
   signal ddram_dqs_p, ddram_dqs_n : std_logic_vector(1 downto 0);
   constant bit_time : time := 1 sec / 230400;

   type card_t is array(0 to 16 * 512 - 1) of std_logic_vector(7 downto 0);
   type words_t is array(natural range <>) of integer;
   -- boot block, loaded at 0 by the boot rom:
   constant prog : words_t := (
      8#012701#, 8#000100#,        -- mov #100,r1
      8#112100#,                   -- 4: movb (r1)+,r0
      8#001406#,                   -- beq 24
      8#105737#, 8#177564#,        -- 10: tstb @#177564
      8#100375#,                   -- bpl 10
      8#110037#, 8#177566#,        -- movb r0,@#177566
      8#000770#,                   -- br 4
      8#000000#);                  -- 24: halt
   constant msg : string := "BOOT OK";

   function init_card return card_t is
      variable c : card_t := (others => x"00");
   begin
      for i in prog'range loop
         c(2 * i) := std_logic_vector(to_unsigned(prog(i) mod 256, 8));
         c(2 * i + 1) := std_logic_vector(to_unsigned(prog(i) / 256, 8));
      end loop;
      for i in msg'range loop
         c(8#100# + i - 1) := std_logic_vector(to_unsigned(character'pos(msg(i)), 8));
      end loop;
      c(8#100# + msg'length) := x"0d";
      c(8#100# + msg'length + 1) := x"0a";
      for i in 512 to c'high loop
         c(i) := std_logic_vector(to_unsigned((i * 7) mod 251, 8));
      end loop;
      return c;
   end function;
begin
   clk <= not clk after 5 ns;

   dut: entity work.n4bsd
   generic map(rh_type => 6, have_vt => have_vt, cons_bps => 230400)
   port map(
      led => led, sw => sw,
      uart_txd => txd, uart_rxd => '1',
      ps2_clk => '1', ps2_data => '1',
      vga_r => vga_r, vga_g => vga_g, vga_b => vga_b, vga_hs => vga_hs, vga_vs => vga_vs,
      sd_reset => open, sd_sck => sd_sck, sd_cmd => sd_cmd, sd_dat0 => sd_dat0, sd_dat3 => sd_dat3,
      ddram_a => open, ddram_ba => open, ddram_ras_n => open, ddram_cas_n => open,
      ddram_we_n => open, ddram_cs_n => open, ddram_dm => open, ddram_dq => ddram_dq,
      ddram_dqs_p => ddram_dqs_p, ddram_dqs_n => ddram_dqs_n,
      ddram_clk_p => open, ddram_clk_n => open, ddram_cke => open, ddram_odt => open,
      clk100mhz => clk, cpu_resetn => resetn
   );

-- VGA screen for sim/vga_view.py
   monitor: if vga_out'length > 0 generate
      mon: entity work.vga_monitor
      generic map(out_file => vga_out, t_pix => 40 ns, bits => 4)
      port map(r => vga_r, g => vga_g, b => vga_b, hs => vga_hs, vs => vga_vs);
   end generate;

-- SD card, SPI mode, SDHC. Every falling edge of sck: take mosi (set by the host at the
-- rising edge before), and set miso for the host's next rising edge.
   card: process
      variable mem : card_t := init_card;
      variable cmd : std_logic_vector(47 downto 0);
      variable b : std_logic;
      variable idle : boolean := true;
      variable r1 : std_logic_vector(7 downto 0);
      variable arg : integer;
      variable byte : std_logic_vector(7 downto 0);

      procedure x(o : std_logic; i : out std_logic) is
      begin
         wait until falling_edge(sd_sck);
         i := sd_cmd;
         sd_dat0 <= o;
      end procedure;

      procedure send(v : std_logic_vector(7 downto 0)) is
         variable d : std_logic;
      begin
         for k in 7 downto 0 loop
            x(v(k), d);
         end loop;
      end procedure;
   begin
      sd_dat0 <= '1';
      loop
         loop
            x('1', b);
            exit when b = '0' and sd_dat3 = '0';
         end loop;
         cmd(47) := '0';
         for k in 46 downto 0 loop
            x('1', b);
            cmd(k) := b;
         end loop;
         arg := to_integer(unsigned(cmd(39 downto 8)));
         if idle then r1 := x"01"; else r1 := x"00"; end if;
         send(x"ff");
         case to_integer(unsigned(cmd(45 downto 40))) is
            when 0 =>
               idle := true;
               send(x"01");
            when 8 =>
               send(r1); send(x"00"); send(x"00"); send(x"01"); send(cmd(15 downto 8));
            when 55 | 16 =>
               send(r1);
            when 41 | 1 =>
               idle := false;
               send(x"00");
            when 58 =>
               send(r1); send(x"c0"); send(x"ff"); send(x"80"); send(x"00");
            when 17 =>
               report "sd: read sector " & integer'image(arg);
               send(r1);
               send(x"ff"); send(x"ff");
               send(x"fe");
               for k in 0 to 511 loop
                  send(mem((arg mod 16) * 512 + k));
               end loop;
               send(x"ff"); send(x"ff");
            when 24 =>
               report "sd: write sector " & integer'image(arg);
               send(r1);
               loop
                  x('1', b);
                  exit when b = '0';
               end loop;
               for k in 0 to 511 loop
                  for j in 7 downto 0 loop
                     x('1', b);
                     byte(j) := b;
                  end loop;
                  mem((arg mod 16) * 512 + k) := byte;
               end loop;
               for k in 0 to 14 loop
                  x('1', b);
               end loop;
               x('1', b);                                            -- last crc bit
               send("11100101");                                     -- data accepted
               for k in 0 to 15 loop
                  x('0', b);                                         -- busy
               end loop;
               x('1', b);
            when others =>
               send(r1 or x"04");
         end case;
      end loop;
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
      loop
         wait for 5 ms;
         report "led " & to_hstring(led);
      end loop;
   end process;
end sim;
