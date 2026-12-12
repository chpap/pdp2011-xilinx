# generate hx8k/vgafont.vhd: the same font rom as ../vgafont.vhd, stored as bytes
import re,sys
src,dst=sys.argv[1],sys.argv[2]
s=open(src).read()
bits=''.join(re.findall(r'^\s*"([01]{64})"',s,re.M))
assert len(bits)==32768
nrows=20
data=[]
for row in range(nrows):
    for ch in range(128):
        b=0
        for col in range(8):
            if bits[row*1024+col*128+ch]=='1': b|=1<<col
        data.append(b)
# rows 20..31 must be empty
assert '1' not in bits[nrows*1024:]
lines=[]
for i in range(0,len(data),16):
    lines.append('      '+','.join('x"%02x"'%d for d in data[i:i+16]))
body=',\n'.join(lines)
hdr=open(src).read().split('library')[0]
out=hdr+'''-- Olimex iCE40HX8K-EVB variant of vgafont.vhd, generated from ../vgafont.vhd by gen-vgafont.py.
-- Same font and same interface, but the rom is 8 bits wide (one byte per font row of a
-- character, bit n = pixel column n) instead of 32768 x 1, so it takes 5 iCE40 block rams
-- instead of 14. ix = row(15..10) & column(9..7) & char(6..0), as in the original.

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity vgafont is
   port(
      ix : in std_logic_vector(15 downto 0);
      pix : out std_logic;
      vgaclk : in std_logic
   );
end vgafont;

architecture implementation of vgafont is

constant nrows : integer := %d;
type font_type is array(0 to nrows * 128 - 1) of std_logic_vector(7 downto 0);
constant vga_font : font_type := (
%s
);

signal fontbyte : std_logic_vector(7 downto 0) := (others => '0');
signal col : integer range 0 to 7 := 0;
signal blank : std_logic := '1';

begin
   process(vgaclk)
      variable row : integer range 0 to 63;
   begin
      if rising_edge(vgaclk) then
         row := to_integer(unsigned(ix(15 downto 10)));
         if row < nrows then
            fontbyte <= vga_font(row * 128 + to_integer(unsigned(ix(6 downto 0))));
            blank <= '0';
         else
            blank <= '1';
         end if;
         col <= to_integer(unsigned(ix(9 downto 7)));
      end if;
   end process;
   pix <= fontbyte(col) and not blank;
end implementation;
''' % (nrows, body)
open(dst,'w').write(out)
