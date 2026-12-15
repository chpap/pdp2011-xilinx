--
-- VGA monitor for simulation. Rebuilds the picture from the sync pulses only, the way a
-- screen does, and streams it line by line to a file or named pipe for sim/vga_view.py.
-- It looks at the pins and nothing else, so it shows what a real monitor would show,
-- sync glitches included.
--
-- Each visible line is one record:
--    2 bytes  line number y (big endian, 0 = first visible line)
--    2 bytes  width  (h_active, big endian)
--    2 bytes  height (v_active, big endian)
--    width x 3 bytes  R, G, B scaled to 0..255
-- A pixel with any bit not 0/1 (U, X, Z ...) is sent as magenta 255,0,255.
--
-- Sampling: every pixel is sampled in its middle, counted from the end of the hsync
-- pulse: pixel x is read at (h_bp + x + 0.5) * t_pix after hsync goes inactive. vsync is
-- read half a pixel after each hsync; the first line after vsync ends is -v_bp.
-- The defaults are 640x480@60 at 25 MHz, as in vga.vhd (hsync ends at column 96, the
-- picture starts at column 144; vsync ends at row 491, 33 lines before row 0).
--
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity vga_monitor is
   generic(
      out_file : string;                                             -- file or named pipe
      t_pix : time := 40 ns;                                         -- pixel period
      h_active : positive := 640;
      v_active : positive := 480;
      h_bp : natural := 48;                                          -- pixels from end of hsync to first visible pixel
      v_bp : natural := 33;                                          -- lines from end of vsync to first visible line
      sync_active : std_logic := '0';                                -- sync pulse polarity
      bits : positive := 4                                           -- bits per colour
   );
   port(
      r : in std_logic_vector(bits - 1 downto 0);
      g : in std_logic_vector(bits - 1 downto 0);
      b : in std_logic_vector(bits - 1 downto 0);
      hs : in std_logic;
      vs : in std_logic
   );
end vga_monitor;

architecture sim of vga_monitor is
begin
   process
      type char_file is file of character;
      file f : char_file open write_mode is out_file;
      variable y : integer := -1000000;                               -- unknown until the first vsync
      variable vs_q : std_logic := not sync_active;
      variable rec : string(1 to 6 + 3 * h_active);
      variable cr, cg, cb : integer;

      -- level 0..2**bits-1 scaled to 0..255, or -1 when a bit is not 0/1
      function level(v : std_logic_vector) return integer is
         variable n : integer := 0;
      begin
         for i in v'range loop
            n := n * 2;
            case v(i) is
               when '1' | 'H' => n := n + 1;
               when '0' | 'L' => null;
               when others => return -1;
            end case;
         end loop;
         return n * 255 / (2 ** v'length - 1);
      end function;

      procedure put16(pos : positive; v : natural) is
      begin
         rec(pos) := character'val((v / 256) mod 256);
         rec(pos + 1) := character'val(v mod 256);
      end procedure;
   begin
      loop
         wait until hs'event and hs /= sync_active and hs'last_value = sync_active;
         wait for t_pix / 2;
         if vs_q = sync_active and vs /= sync_active then
            y := -v_bp;
         else
            y := y + 1;
         end if;
         vs_q := vs;
         if y >= 0 and y < v_active then
            wait for h_bp * t_pix;
            for x in 0 to h_active - 1 loop
               cr := level(r);
               cg := level(g);
               cb := level(b);
               if cr < 0 or cg < 0 or cb < 0 then
                  cr := 255; cg := 0; cb := 255;
               end if;
               rec(7 + 3 * x) := character'val(cr);
               rec(8 + 3 * x) := character'val(cg);
               rec(9 + 3 * x) := character'val(cb);
               if x < h_active - 1 then
                  wait for t_pix;
               end if;
            end loop;
            put16(1, y);
            put16(3, h_active);
            put16(5, v_active);
            for i in rec'range loop
               write(f, rec(i));
            end loop;
            flush(f);
         end if;
      end loop;
   end process;
end sim;
